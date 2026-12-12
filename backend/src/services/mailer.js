import nodemailer from 'nodemailer';
import { config } from '../config.js';

let transporter = null;

function getTransporter() {
  if (transporter) return transporter;
  if (!config.smtp.host) return null;
  transporter = nodemailer.createTransport({
    host: config.smtp.host,
    port: config.smtp.port,
    secure: config.smtp.secure,
    auth: config.smtp.user
      ? { user: config.smtp.user, pass: config.smtp.pass }
      : undefined,
  });
  return transporter;
}

export async function sendVerificationEmail({ to, name, token }) {
  const verifyUrl = `${config.appBaseUrl}/api/auth/verify-email?token=${encodeURIComponent(token)}`;
  const subject = 'Verify your SUST SWE Society email';
  const text =
    `Hi ${name},\n\n` +
    `Please verify your email address for SUST SWE Society by opening the link below:\n` +
    `${verifyUrl}\n\n` +
    `Or paste this verification code in the app:\n${token}\n\n` +
    `This link expires in 24 hours.\n`;

  const tx = getTransporter();
  if (!tx) {
    console.log(`[DEV MAILER] Verification email to ${to}\n  URL: ${verifyUrl}\n  Token: ${token}`);
    return;
  }
  await tx.sendMail({
    from: config.smtp.from,
    to,
    subject,
    text,
  });
}

export async function sendPasswordResetEmail({ to, name, token }) {
  const subject = 'Reset your SUST SWE Society password';
  const text =
    `Hi ${name},\n\n` +
    `We received a request to reset your SUST SWE Society password.\n` +
    `Enter this reset code in the app (valid for 1 hour):\n${token}\n\n` +
    `If you did not request this, you can safely ignore this email.\n`;

  const tx = getTransporter();
  if (!tx) {
    console.log(`[DEV MAILER] Password reset email to ${to}\n  Reset Code: ${token}`);
    return;
  }
  await tx.sendMail({
    from: config.smtp.from,
    to,
    subject,
    text,
  });
}
