import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireVerifiedEmail,
} from '../middleware/auth.js';
import { toPublicUser } from '../utils/userMapper.js';

export const usersRouter = express.Router();

const VALID_TYPES = new Set(['student', 'alumni', 'faculty']);

// GET /api/users/me
usersRouter.get('/me', requireAuth, (req, res) => {
  res.json({ user: toPublicUser(req.user) });
});

// PUT /api/users/me/onboarding
usersRouter.put(
  '/me/onboarding',
  requireAuth,
  requireVerifiedEmail,
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const name = String(b.name || req.user.name).trim();
      const type = VALID_TYPES.has(b.type) ? b.type : req.user.type;
      const regNo = String(b.regNo || '').trim();
      const session =
        type === 'faculty' ? 'Faculty' : String(b.session || '').trim();
      const isSustStudent =
        type === 'student' &&
        req.user.email.toLowerCase().endsWith('@student.sust.edu');
      const approved = req.user.approved || isSustStudent;

      const links = sanitizeLinks(b.links);
      const { rows } = await query(
        `UPDATE users
         SET name = $1,
             reg_no = $2,
             session = $3,
             type = $4,
             approved = $5,
             company = $6,
             job_role = $7,
             location = $8,
             domain = $9,
             open_to_mentor = $10,
             bio = $11,
             links = $12::jsonb,
             onboarding_complete = TRUE
         WHERE uid = $13
         RETURNING *`,
        [
          name,
          regNo,
          session,
          type,
          approved,
          String(b.company || '').trim(),
          String(b.jobRole || '').trim(),
          String(b.location || '').trim(),
          type === 'alumni' ? String(b.domain || '').trim() : '',
          type === 'alumni' && Boolean(b.openToMentor),
          String(b.bio || '').trim().slice(0, 160),
          JSON.stringify(links),
          req.user.uid,
        ],
      );
      return res.json({ user: toPublicUser(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// PATCH /api/users/me (non-privileged profile fields only)
usersRouter.patch(
  '/me',
  requireAuth,
  requireVerifiedEmail,
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const name = String(b.name ?? req.user.name).trim();
      if (name.length < 2) {
        return res.status(400).json({
          code: 'invalid-name',
          message: 'Name must be at least 2 characters.',
        });
      }
      const skills = Array.isArray(b.skills)
        ? b.skills
            .map((s) => String(s).trim())
            .filter(Boolean)
            .slice(0, 5)
        : req.user.skills;
      const links = b.links ? sanitizeLinks(b.links) : req.user.links;

      const { rows } = await query(
        `UPDATE users
         SET name = $1,
             reg_no = $2,
             session = $3,
             company = $4,
             job_role = $5,
             location = $6,
             domain = $7,
             open_to_mentor = $8,
             bio = $9,
             skills = $10,
             links = $11::jsonb
         WHERE uid = $12
         RETURNING *`,
        [
          name,
          String(b.regNo ?? req.user.reg_no).trim(),
          String(b.session ?? req.user.session).trim(),
          String(b.company ?? req.user.company).trim(),
          String(b.jobRole ?? req.user.job_role).trim(),
          String(b.location ?? req.user.location).trim(),
          String(b.domain ?? req.user.domain).trim(),
          typeof b.openToMentor === 'boolean'
            ? b.openToMentor
            : req.user.open_to_mentor,
          String(b.bio ?? req.user.bio).trim().slice(0, 160),
          skills,
          JSON.stringify(links),
          req.user.uid,
        ],
      );
      return res.json({ user: toPublicUser(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// GET /api/users (approved directory)
usersRouter.get('/', requireAuth, requireApproved, async (_req, res, next) => {
  try {
    const { rows } = await query(
      'SELECT * FROM users WHERE approved = TRUE ORDER BY session DESC, name ASC',
    );
    return res.json({ users: rows.map(toPublicUser) });
  } catch (err) {
    next(err);
  }
});

// GET /api/users/:uid
usersRouter.get('/:uid', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const { rows } = await query('SELECT * FROM users WHERE uid = $1', [
      req.params.uid,
    ]);
    if (rows.length === 0) {
      return res.status(404).json({ code: 'not-found', message: 'User not found.' });
    }
    return res.json({ user: toPublicUser(rows[0]) });
  } catch (err) {
    next(err);
  }
});

function sanitizeLinks(raw) {
  const l = raw && typeof raw === 'object' ? raw : {};
  return {
    linkedin: String(l.linkedin || '').trim(),
    github: String(l.github || '').trim(),
    facebook: String(l.facebook || '').trim(),
    instagram: String(l.instagram || '').trim(),
    codeforces: String(l.codeforces || '').trim(),
    portfolio: String(l.portfolio || '').trim(),
  };
}
