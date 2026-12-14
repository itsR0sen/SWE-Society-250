import { query } from '../db/pool.js';
import { verifyAccessToken } from '../services/crypto.js';

/**
 * Verifies the Bearer JWT access token and loads the current user row from Postgres.
 */
export async function requireAuth(req, res, next) {
  try {
    const header = req.headers.authorization || '';
    if (!header.startsWith('Bearer ')) {
      return res.status(401).json({
        code: 'unauthorized',
        message: 'Authentication required.',
      });
    }
    const token = header.slice('Bearer '.length).trim();
    const payload = verifyAccessToken(token);
    const { rows } = await query('SELECT * FROM users WHERE uid = $1', [payload.sub]);
    if (rows.length === 0) {
      return res.status(401).json({
        code: 'invalid-session',
        message: 'User account no longer exists.',
      });
    }
    req.user = rows[0];
    next();
  } catch (err) {
    return res.status(401).json({
      code: 'invalid-token',
      message: 'Session expired or invalid. Please sign in again.',
    });
  }
}

export function requireVerifiedEmail(req, res, next) {
  if (!req.user?.email_verified) {
    return res.status(403).json({
      code: 'email-not-verified',
      message: 'Please verify your email address before continuing.',
    });
  }
  next();
}

export function requireApproved(req, res, next) {
  if (!req.user?.email_verified || !req.user?.approved) {
    return res.status(403).json({
      code: 'account-not-approved',
      message: 'Your account is awaiting admin verification.',
    });
  }
  next();
}

export function requireRole(...allowedRoles) {
  return (req, res, next) => {
    if (!req.user || !req.user.approved || !allowedRoles.includes(req.user.role)) {
      return res.status(403).json({
        code: 'forbidden',
        message: 'You do not have permission to perform this action.',
      });
    }
    next();
  };
}
