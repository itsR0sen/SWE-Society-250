import nodemailer, { type Transporter } from 'nodemailer';
import { env } from '../config/env.js';
import type { OtpPurpose } from './crypto.js';

export interface CapturedOtpEmail {
  to: string;
  purpose: OtpPurpose;
  otp: string;
  subject: string;
  sentAt: Date;
}

export interface Mailer {
  sendOtpEmail(params: { to: string; otp: string; purpose: OtpPurpose; fullName?: string }): Promise<void>;
  getCapturedOtps(): readonly CapturedOtpEmail[];
  getLatestOtpFor(email: string, purpose?: OtpPurpose): string | null;
  clearCapturedOtps(): void;
}

export interface CreateMailerOptions {
  captureOutbox?: boolean;
  useJsonTransport?: boolean;
}

const globalCapturedOtps: CapturedOtpEmail[] = [];

export function getGlobalCapturedOtps(): readonly CapturedOtpEmail[] {
  return globalCapturedOtps;
}

export function getLatestGlobalOtp(email: string, purpose?: OtpPurpose): string | null {
  const normalized = email.trim().toLowerCase();
  for (let i = globalCapturedOtps.length - 1; i >= 0; i -= 1) {
    const entry = globalCapturedOtps[i];
    if (!entry) continue;
    if (entry.to === normalized && (!purpose || entry.purpose === purpose)) {
      return entry.otp;
    }
  }
  return null;
}

export function clearGlobalCapturedOtps(): void {
  globalCapturedOtps.length = 0;
}

export function createMailer(options: CreateMailerOptions = {}): Mailer {
  const isTestEnv = env.NODE_ENV === 'test';
  const shouldUseJsonTransport = options.useJsonTransport ?? isTestEnv;
  const shouldCapture = options.captureOutbox ?? isTestEnv;

  const transporter: Transporter = shouldUseJsonTransport
    ? nodemailer.createTransport({ jsonTransport: true })
    : nodemailer.createTransport({
        host: env.SMTP_HOST,
        port: env.SMTP_PORT,
        secure: env.SMTP_SECURE,
        auth:
          env.SMTP_USER.length > 0
            ? {
                user: env.SMTP_USER,
                pass: env.SMTP_PASS,
              }
            : undefined,
      });

  const captured: CapturedOtpEmail[] = [];

  return {
    async sendOtpEmail({ to, otp, purpose, fullName }) {
      const normalizedTo = to.trim().toLowerCase();
      const subject =
        purpose === 'signup_verify'
          ? 'Verify your SUST SWE Society account'
          : 'Reset your SUST SWE Society password';
      const greeting = fullName ? `Hello ${fullName},` : 'Hello,';
      const actionLine =
        purpose === 'signup_verify'
          ? 'Use the 6-digit verification code below to verify your email address:'
          : 'Use the 6-digit verification code below to reset your password:';

      const text = [
        greeting,
        '',
        actionLine,
        '',
        `    ${otp}`,
        '',
        'This code expires in 10 minutes. Do not share it with anyone.',
        '',
        'SUST SWE Society',
      ].join('\n');

      try {
        await transporter.sendMail({
          from: env.SMTP_FROM,
          to: normalizedTo,
          subject,
          text,
        });
      } catch (err) {
        const code = (err as { code?: string } | null)?.code;
        const message = err instanceof Error ? err.message : '';
        const isConnRefused =
          code === 'ECONNREFUSED' ||
          code === 'ESOCKET' ||
          code === 'ECONNECTION' ||
          message.includes('ECONNREFUSED');
        const isLocalDevSmtp =
          env.NODE_ENV === 'development' &&
          (env.SMTP_HOST === 'localhost' || env.SMTP_HOST === '127.0.0.1') &&
          isConnRefused;
        if (isLocalDevSmtp) {
          console.warn(
            `[DEV MAIL FALLBACK] SMTP ${env.SMTP_HOST}:${env.SMTP_PORT} unreachable. OTP for ${normalizedTo} (${purpose}): ${otp}`,
          );
        } else {
          throw err;
        }
      }

      if (shouldCapture) {
        const entry: CapturedOtpEmail = {
          to: normalizedTo,
          purpose,
          otp,
          subject,
          sentAt: new Date(),
        };
        captured.push(entry);
        globalCapturedOtps.push(entry);
      }
    },

    getCapturedOtps() {
      return captured;
    },

    getLatestOtpFor(email: string, purpose?: OtpPurpose) {
      const normalized = email.trim().toLowerCase();
      for (let i = captured.length - 1; i >= 0; i -= 1) {
        const entry = captured[i];
        if (!entry) continue;
        if (entry.to === normalized && (!purpose || entry.purpose === purpose)) {
          return entry.otp;
        }
      }
      return null;
    },

    clearCapturedOtps() {
      captured.length = 0;
    },
  };
}
