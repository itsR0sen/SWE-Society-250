import express from 'express';
import rateLimit from 'express-rate-limit';
import { config } from '../config.js';
import { query } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import {
  generateOpaqueToken,
  hashPassword,
  sha256,
  signAccessToken,
  validatePasswordStrength,
  verifyPassword,
} from '../services/crypto.js';
import {
  sendPasswordResetEmail,
  sendVerificationEmail,
} from '../services/mailer.js';
import { toPublicUser } from '../utils/userMapper.js';

export const authRouter = express.Router();

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 30,
  standardHeaders: true,
  legacyHeaders: false,
  message: {
    code: 'too-many-requests',
    message: 'Too many authentication attempts. Please wait a few minutes.',
  },
});

const EMAIL_RE = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;
const VALID_TYPES = new Set(['student', 'alumni', 'faculty']);

async function issueSessionTokens(user, req) {
  const accessToken = signAccessToken(user);
  const refreshToken = generateOpaqueToken(48);
  const expiresAt = new Date(
    Date.now() + config.jwtRefreshExpiresDays * 24 * 60 * 60 * 1000,
  );
  await query(
    `INSERT INTO refresh_tokens (user_id, token_hash, user_agent, ip_address, expires_at)
     VALUES ($1, $2, $3, $4, $5)`,
    [
      user.uid,
      sha256(refreshToken),
      (req.headers['user-agent'] || '').slice(0, 255),
      req.ip || '',
      expiresAt,
    ],
  );
  return { accessToken, refreshToken };
}

async function createAndSendVerificationToken(user) {
  const rawToken = generateOpaqueToken(24);
  const expiresAt = new Date(Date.now() + 24 * 60 * 60 * 1000);
  await query(
    `INSERT INTO email_verification_tokens (user_id, token_hash, expires_at)
     VALUES ($1, $2, $3)`,
    [user.uid, sha256(rawToken), expiresAt],
  );
  await sendVerificationEmail({
    to: user.email,
    name: user.name,
    token: rawToken,
  });
  return rawToken;
}

// POST /api/auth/register
authRouter.post('/register', authLimiter, async (req, res, next) => {
  try {
    const name = String(req.body?.name || '').trim();
    const email = String(req.body?.email || '').trim().toLowerCase();
    const password = String(req.body?.password || '');
    const type = VALID_TYPES.has(req.body?.type) ? req.body.type : 'student';

    if (name.length < 2) {
      return res.status(400).json({
        code: 'invalid-name',
        message: 'Name must be at least 2 characters.',
      });
    }
    if (!EMAIL_RE.test(email)) {
      return res.status(400).json({
        code: 'invalid-email',
        message: 'Enter a valid email address.',
      });
    }
    const passErr = validatePasswordStrength(password);
    if (passErr) {
      return res.status(400).json({ code: 'weak-password', message: passErr });
    }

    const existing = await query(
      'SELECT uid FROM users WHERE LOWER(email) = $1',
      [email],
    );
    if (existing.rows.length > 0) {
      return res.status(409).json({
        code: 'email-already-in-use',
        message: 'An account already exists with this email. Sign in instead.',
      });
    }

    const passwordHash = await hashPassword(password);
    const isSustStudent =
      type === 'student' && email.endsWith('@student.sust.edu');

    const { rows } = await query(
      `INSERT INTO users (name, email, password_hash, type, approved, email_verified, onboarding_complete, last_sign_in_at)
       VALUES ($1, $2, $3, $4, $5, FALSE, FALSE, NOW())
       RETURNING *`,
      [name, email, passwordHash, type, isSustStudent],
    );
    const user = rows[0];

    await createAndSendVerificationToken(user);
    const tokens = await issueSessionTokens(user, req);

    return res.status(201).json({
      user: toPublicUser(user),
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/auth/verify-email?token=... (for clicking link in email)
authRouter.get('/verify-email', async (req, res, next) => {
  try {
    const token = String(req.query?.token || '').trim();
    if (!token) {
      return res.status(400).send('Missing verification token.');
    }
    const result = await verifyEmailToken(token);
    if (!result.ok) {
      return res.status(400).send(result.message);
    }
    return res
      .status(200)
      .send('Email verified successfully. You can now return to the SUST SWE Society app.');
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/verify-email (for entering verification code in app)
authRouter.post('/verify-email', authLimiter, async (req, res, next) => {
  try {
    const token = String(req.body?.token || '').trim();
    if (!token) {
      return res.status(400).json({
        code: 'invalid-token',
        message: 'Verification token is required.',
      });
    }
    const result = await verifyEmailToken(token);
    if (!result.ok) {
      return res.status(400).json({
        code: 'invalid-action-code',
        message: result.message,
      });
    }
    return res.json({ user: toPublicUser(result.user) });
  } catch (err) {
    next(err);
  }
});

async function verifyEmailToken(rawToken) {
  const hash = sha256(rawToken);
  const { rows } = await query(
    `SELECT * FROM email_verification_tokens
     WHERE token_hash = $1 AND used_at IS NULL AND expires_at > NOW()`,
    [hash],
  );
  if (rows.length === 0) {
    return {
      ok: false,
      message: 'Verification link is invalid or has expired. Request a new one.',
    };
  }
  const record = rows[0];
  await query(
    'UPDATE email_verification_tokens SET used_at = NOW() WHERE id = $1',
    [record.id],
  );
  const updated = await query(
    'UPDATE users SET email_verified = TRUE WHERE uid = $1 RETURNING *',
    [record.user_id],
  );
  return { ok: true, user: updated.rows[0] };
}

// POST /api/auth/verify-email-confirm
// In production (SMTP configured), returns real verification status.
// In dev/demo mode (no SMTP configured), confirms email immediately on button tap.
authRouter.post(
  '/verify-email-confirm',
  requireAuth,
  async (req, res, next) => {
    try {
      if (req.user.email_verified) {
        return res.json({ user: toPublicUser(req.user) });
      }
      if (!config.smtp.host && !config.isProd) {
        const { rows } = await query(
          'UPDATE users SET email_verified = TRUE WHERE uid = $1 RETURNING *',
          [req.user.uid],
        );
        return res.json({ user: toPublicUser(rows[0]) });
      }
      return res.json({ user: toPublicUser(req.user) });
    } catch (err) {
      next(err);
    }
  },
);

// POST /api/auth/resend-verification
authRouter.post(
  '/resend-verification',
  authLimiter,
  requireAuth,
  async (req, res, next) => {
    try {
      if (req.user.email_verified) {
        return res.json({ message: 'Email is already verified.' });
      }
      await createAndSendVerificationToken(req.user);
      return res.json({ message: 'Verification email sent.' });
    } catch (err) {
      next(err);
    }
  },
);

// POST /api/auth/login
authRouter.post('/login', authLimiter, async (req, res, next) => {
  try {
    const email = String(req.body?.email || '').trim().toLowerCase();
    const password = String(req.body?.password || '');

    if (!EMAIL_RE.test(email) || !password) {
      return res.status(400).json({
        code: 'invalid-credential',
        message: 'Invalid email or password.',
      });
    }

    const { rows } = await query(
      'SELECT * FROM users WHERE LOWER(email) = $1',
      [email],
    );
    if (rows.length === 0) {
      return res.status(401).json({
        code: 'invalid-credential',
        message: 'Invalid email or password.',
      });
    }

    const user = rows[0];
    const valid = await verifyPassword(password, user.password_hash);
    if (!valid) {
      return res.status(401).json({
        code: 'invalid-credential',
        message: 'Invalid email or password.',
      });
    }

    const updated = await query(
      'UPDATE users SET last_sign_in_at = NOW() WHERE uid = $1 RETURNING *',
      [user.uid],
    );
    const tokens = await issueSessionTokens(updated.rows[0], req);

    return res.json({
      user: toPublicUser(updated.rows[0]),
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/refresh (rotates refresh token)
authRouter.post('/refresh', async (req, res, next) => {
  try {
    const refreshToken = String(req.body?.refreshToken || '').trim();
    if (!refreshToken) {
      return res.status(401).json({
        code: 'missing-refresh-token',
        message: 'Refresh token is required.',
      });
    }
    const hash = sha256(refreshToken);
    const { rows } = await query(
      `SELECT * FROM refresh_tokens
       WHERE token_hash = $1 AND revoked_at IS NULL AND expires_at > NOW()`,
      [hash],
    );
    if (rows.length === 0) {
      return res.status(401).json({
        code: 'invalid-refresh-token',
        message: 'Session expired. Please sign in again.',
      });
    }
    const record = rows[0];
    await query('UPDATE refresh_tokens SET revoked_at = NOW() WHERE id = $1', [
      record.id,
    ]);

    const userRes = await query('SELECT * FROM users WHERE uid = $1', [
      record.user_id,
    ]);
    if (userRes.rows.length === 0) {
      return res.status(401).json({
        code: 'invalid-session',
        message: 'User no longer exists.',
      });
    }
    const tokens = await issueSessionTokens(userRes.rows[0], req);
    return res.json({
      user: toPublicUser(userRes.rows[0]),
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/logout
authRouter.post('/logout', async (req, res, next) => {
  try {
    const refreshToken = String(req.body?.refreshToken || '').trim();
    if (refreshToken) {
      await query(
        'UPDATE refresh_tokens SET revoked_at = NOW() WHERE token_hash = $1',
        [sha256(refreshToken)],
      );
    }
    return res.json({ message: 'Signed out.' });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/forgot-password
authRouter.post('/forgot-password', authLimiter, async (req, res, next) => {
  try {
    const email = String(req.body?.email || '').trim().toLowerCase();
    if (!EMAIL_RE.test(email)) {
      return res.status(400).json({
        code: 'invalid-email',
        message: 'Enter a valid email address.',
      });
    }

    const { rows } = await query(
      'SELECT uid, name, email FROM users WHERE LOWER(email) = $1',
      [email],
    );
    let demoResetCode = null;
    if (rows.length > 0) {
      const user = rows[0];
      const rawCode = generateOpaqueToken(16);
      const expiresAt = new Date(Date.now() + 60 * 60 * 1000); // 1 hour
      await query(
        `INSERT INTO password_reset_tokens (user_id, token_hash, expires_at)
         VALUES ($1, $2, $3)`,
        [user.uid, sha256(rawCode), expiresAt],
      );
      await sendPasswordResetEmail({
        to: user.email,
        name: user.name,
        token: rawCode,
      });
      if (!config.smtp.host && !config.isProd) {
        demoResetCode = rawCode;
      }
    }

    // Always return neutral 200 to prevent account enumeration.
    return res.json({
      message:
        'If an account exists for that email, a password reset code has been sent.',
      ...(demoResetCode ? { demoResetCode } : {}),
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/reset-password
authRouter.post('/reset-password', authLimiter, async (req, res, next) => {
  try {
    const code = String(req.body?.code || '').trim();
    const newPassword = String(req.body?.newPassword || '');

    if (!code) {
      return res.status(400).json({
        code: 'invalid-action-code',
        message: 'Reset code is required.',
      });
    }
    const passErr = validatePasswordStrength(newPassword);
    if (passErr) {
      return res.status(400).json({ code: 'weak-password', message: passErr });
    }

    const { rows } = await query(
      `SELECT * FROM password_reset_tokens
       WHERE token_hash = $1 AND used_at IS NULL AND expires_at > NOW()`,
      [sha256(code)],
    );
    if (rows.length === 0) {
      return res.status(400).json({
        code: 'invalid-action-code',
        message:
          'This reset code is invalid or has expired. Request a new password reset email.',
      });
    }

    const record = rows[0];
    const newHash = await hashPassword(newPassword);
    await query('UPDATE users SET password_hash = $1 WHERE uid = $2', [
      newHash,
      record.user_id,
    ]);
    await query(
      'UPDATE password_reset_tokens SET used_at = NOW() WHERE id = $1',
      [record.id],
    );
    // Revoke all existing sessions after password reset.
    await query(
      'UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = $1 AND revoked_at IS NULL',
      [record.user_id],
    );

    return res.json({ message: 'Password reset successfully.' });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/change-password
authRouter.post('/change-password', requireAuth, async (req, res, next) => {
  try {
    const currentPassword = String(req.body?.currentPassword || '');
    const newPassword = String(req.body?.newPassword || '');

    const valid = await verifyPassword(currentPassword, req.user.password_hash);
    if (!valid) {
      return res.status(401).json({
        code: 'wrong-password',
        message: 'Current password is incorrect.',
      });
    }
    const passErr = validatePasswordStrength(newPassword);
    if (passErr) {
      return res.status(400).json({ code: 'weak-password', message: passErr });
    }

    const newHash = await hashPassword(newPassword);
    await query('UPDATE users SET password_hash = $1 WHERE uid = $2', [
      newHash,
      req.user.uid,
    ]);
    // Revoke all existing refresh tokens and issue a fresh session.
    await query(
      'UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = $1 AND revoked_at IS NULL',
      [req.user.uid],
    );
    const tokens = await issueSessionTokens(req.user, req);
    return res.json({
      message: 'Password updated successfully.',
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});
