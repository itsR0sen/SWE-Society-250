import crypto from 'node:crypto';
import argon2 from 'argon2';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';
import { ForbiddenError, UnauthorizedError } from './errors.js';

export type OtpPurpose = 'signup_verify' | 'password_reset';

export interface AccessTokenPayload {
  sub: string;
  personId: string;
  tv: number;
}

export interface StepUpTokenPayload {
  sub: string;
  scope: 'step_up';
  jti: string;
}

const CONCERN_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

export async function hashPassword(password: string): Promise<string> {
  return argon2.hash(password, {
    type: argon2.argon2id,
    memoryCost: 19456,
    timeCost: 2,
    parallelism: 1,
  });
}

export async function verifyPassword(hash: string, password: string): Promise<boolean> {
  try {
    return await argon2.verify(hash, password);
  } catch {
    return false;
  }
}

export function generateOtpCode(): string {
  return crypto.randomInt(0, 1_000_000).toString().padStart(6, '0');
}

export function hashOtp(
  otp: string,
  userId: string,
  purpose: OtpPurpose,
  pepper: string = env.OTP_PEPPER,
): string {
  return crypto
    .createHash('sha256')
    .update(`${otp}:${userId}:${purpose}:${pepper}`)
    .digest('hex');
}

export function safeTimingEqual(a: string, b: string): boolean {
  const bufA = Buffer.from(a, 'utf8');
  const bufB = Buffer.from(b, 'utf8');
  if (bufA.length !== bufB.length) {
    return false;
  }
  return crypto.timingSafeEqual(bufA, bufB);
}

export function generateRefreshToken(): string {
  return crypto.randomBytes(48).toString('base64url');
}

export function hashRefreshToken(token: string): string {
  return crypto.createHash('sha256').update(token).digest('hex');
}

export function signAccessToken(
  payload: AccessTokenPayload,
  secret: string = env.JWT_ACCESS_SECRET,
  ttlMinutes: number = env.ACCESS_TOKEN_TTL_MIN,
): string {
  return jwt.sign(
    {
      personId: payload.personId,
      tv: payload.tv,
    },
    secret,
    {
      algorithm: 'HS256',
      subject: payload.sub,
      expiresIn: ttlMinutes * 60,
    },
  );
}

export function verifyAccessToken(
  token: string,
  secret: string = env.JWT_ACCESS_SECRET,
): AccessTokenPayload {
  try {
    const decoded = jwt.verify(token, secret, { algorithms: ['HS256'] });
    if (
      typeof decoded !== 'object' ||
      decoded === null ||
      typeof decoded.sub !== 'string' ||
      typeof (decoded as Record<string, unknown>).personId !== 'string' ||
      typeof (decoded as Record<string, unknown>).tv !== 'number'
    ) {
      throw new UnauthorizedError('invalid_token', 'Invalid access token.');
    }
    return {
      sub: decoded.sub,
      personId: (decoded as Record<string, unknown>).personId as string,
      tv: (decoded as Record<string, unknown>).tv as number,
    };
  } catch (err) {
    if (err instanceof UnauthorizedError) {
      throw err;
    }
    throw new UnauthorizedError('invalid_token', 'Access token is invalid or expired.');
  }
}

export function signStepUpToken(
  userId: string,
  secret: string = env.JWT_STEPUP_SECRET,
  ttlSec: number = env.STEPUP_TOKEN_TTL_SEC,
): string {
  return jwt.sign(
    {
      scope: 'step_up',
      jti: crypto.randomUUID(),
    },
    secret,
    {
      algorithm: 'HS256',
      subject: userId,
      expiresIn: ttlSec,
    },
  );
}

export function verifyStepUpToken(
  token: string,
  secret: string = env.JWT_STEPUP_SECRET,
): StepUpTokenPayload {
  try {
    const decoded = jwt.verify(token, secret, { algorithms: ['HS256'] });
    if (
      typeof decoded !== 'object' ||
      decoded === null ||
      typeof decoded.sub !== 'string' ||
      (decoded as Record<string, unknown>).scope !== 'step_up' ||
      typeof (decoded as Record<string, unknown>).jti !== 'string'
    ) {
      throw new ForbiddenError('step_up_required', 'Valid X-Step-Up token is required.');
    }
    return {
      sub: decoded.sub,
      scope: 'step_up',
      jti: (decoded as Record<string, unknown>).jti as string,
    };
  } catch (err) {
    if (err instanceof ForbiddenError) {
      throw err;
    }
    throw new ForbiddenError('step_up_required', 'Step-up verification is expired or invalid.');
  }
}

export function generateConcernTrackingCode(): string {
  const chars: string[] = [];
  for (let i = 0; i < 8; i += 1) {
    const idx = crypto.randomInt(0, CONCERN_ALPHABET.length);
    chars.push(CONCERN_ALPHABET[idx] ?? 'A');
  }
  return `SWE-${chars.slice(0, 4).join('')}-${chars.slice(4, 8).join('')}`;
}

export function normalizeConcernTrackingCode(raw: string): string {
  return raw.normalize('NFC').trim().toUpperCase();
}

export function maskConcernTrackingCode(code: string): string {
  const normalized = normalizeConcernTrackingCode(code);
  const parts = normalized.split('-');
  if (parts.length === 3 && parts[2]) {
    return `SWE-****-${parts[2]}`;
  }
  return 'SWE-****-****';
}

export function hashConcernTrackingCode(
  code: string,
  pepper: string = env.CONCERN_PEPPER,
): string {
  const normalized = normalizeConcernTrackingCode(code);
  return crypto.createHash('sha256').update(`${normalized}:${pepper}`).digest('hex');
}
