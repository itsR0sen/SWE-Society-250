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
  sendBulkAccountCreatedEmail(params: { to: string; fullName: string; kind: string }): Promise<void>;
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
  const isLocalDevNoSmtp =
    env.NODE_ENV === 'development' &&
    env.SMTP_HOST === 'localhost' &&
    env.SMTP_USER.length === 0;
  const shouldUseJsonTransport =
    options.useJsonTransport ?? (isTestEnv || isLocalDevNoSmtp);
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

      await transporter.sendMail({
        from: env.SMTP_FROM,
        to: normalizedTo,
        subject,
        text,
      });

      if (isLocalDevNoSmtp) {
        console.log(`[DEV MAILER] OTP for ${normalizedTo} (${purpose}): ${otp}`);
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

    async sendBulkAccountCreatedEmail({ to, fullName, kind }) {
      const normalizedTo = to.trim().toLowerCase();
      const subject = 'Your SUST SWE Society account has been created';
      const greeting = fullName ? `Hello ${fullName},` : 'Hello,';
      const text = [
        greeting,
        '',
        `An account (${kind}) has been created for you on the SUST SWE Society app using ${normalizedTo}.`,
        '',
        'Your temporary initial password is the full prefix of your email address before the "@" symbol.',
        'For your security, please sign in and reset your password as soon as possible.',
        '',
        'SUST SWE Society',
      ].join('\n');

      await transporter.sendMail({
        from: env.SMTP_FROM,
        to: normalizedTo,
        subject,
        text,
      });

      if (isLocalDevNoSmtp) {
        console.log(
          `[DEV MAILER] Account created email sent to ${normalizedTo} (${fullName}, ${kind}) — initial password is email prefix before "@"; advised to reset password ASAP.`,
        );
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
