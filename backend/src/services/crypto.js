import crypto from 'node:crypto';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { config } from '../config.js';

const BCRYPT_ROUNDS = 12;

export async function hashPassword(password) {
  return bcrypt.hash(password, BCRYPT_ROUNDS);
}

export async function verifyPassword(password, hash) {
  return bcrypt.compare(password, hash);
}

export function generateOpaqueToken(bytes = 32) {
  return crypto.randomBytes(bytes).toString('hex');
}

export function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

export function signAccessToken(user) {
  return jwt.sign(
    {
      sub: user.uid,
      email: user.email,
      role: user.role,
      emailVerified: Boolean(user.email_verified),
      approved: Boolean(user.approved),
    },
    config.jwtAccessSecret,
    {
      algorithm: 'HS256',
      expiresIn: config.jwtAccessExpiresIn,
    },
  );
}

export function verifyAccessToken(token) {
  return jwt.verify(token, config.jwtAccessSecret, {
    algorithms: ['HS256'],
  });
}

export function validatePasswordStrength(password) {
  if (typeof password !== 'string' || password.length < 8) {
    return 'Password must be at least 8 characters.';
  }
  if (!/[A-Z]/.test(password)) {
    return 'Password must include at least one uppercase letter.';
  }
  if (!/[a-z]/.test(password)) {
    return 'Password must include at least one lowercase letter.';
  }
  if (!/[0-9]/.test(password)) {
    return 'Password must include at least one number.';
  }
  return null;
}
