import express from 'express';
import { query } from '../db/pool.js';
import { requireAuth, requireRole } from '../middleware/auth.js';
import { toPublicUser } from '../utils/userMapper.js';

export const adminRouter = express.Router();

const VALID_ROLES = new Set(['user', 'committee', 'moderator', 'gs', 'advisor']);

// GET /api/admin/users (moderators, GS, advisor)
adminRouter.get(
  '/users',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (_req, res, next) => {
    try {
      const { rows } = await query(
        'SELECT * FROM users ORDER BY created_at DESC',
      );
      return res.json({ users: rows.map(toPublicUser) });
    } catch (err) {
      next(err);
    }
  },
);

// PATCH /api/admin/users/:uid/approve
adminRouter.patch(
  '/users/:uid/approve',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const approved = Boolean(req.body?.approved);
      const { rows } = await query(
        'UPDATE users SET approved = $1 WHERE uid = $2 RETURNING *',
        [approved, req.params.uid],
      );
      if (rows.length === 0) {
        return res.status(404).json({ code: 'not-found', message: 'User not found.' });
      }
      return res.json({ user: toPublicUser(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// PATCH /api/admin/users/:uid/membership
adminRouter.patch(
  '/users/:uid/membership',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const isMember = Boolean(req.body?.isMember);
      const current = await query('SELECT member_id FROM users WHERE uid = $1', [
        req.params.uid,
      ]);
      if (current.rows.length === 0) {
        return res.status(404).json({ code: 'not-found', message: 'User not found.' });
      }

      let memberId = current.rows[0].member_id;
      if (isMember && !memberId) {
        const seqRes = await query("SELECT nextval('member_id_seq') AS seq");
        const seq = String(seqRes.rows[0].seq).padStart(4, '0');
        memberId = `SWE-${new Date().getFullYear()}-${seq}`;
      }

      const { rows } = await query(
        'UPDATE users SET is_member = $1, member_id = $2 WHERE uid = $3 RETURNING *',
        [isMember, memberId, req.params.uid],
      );
      return res.json({ user: toPublicUser(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// PATCH /api/admin/users/:uid/role (GS and Faculty Advisor only)
adminRouter.patch(
  '/users/:uid/role',
  requireAuth,
  requireRole('gs', 'advisor'),
  async (req, res, next) => {
    try {
      const role = String(req.body?.role || '');
      if (!VALID_ROLES.has(role)) {
        return res.status(400).json({
          code: 'invalid-role',
          message: 'Invalid role specified.',
        });
      }
      const { rows } = await query(
        'UPDATE users SET role = $1 WHERE uid = $2 RETURNING *',
        [role, req.params.uid],
      );
      if (rows.length === 0) {
        return res.status(404).json({ code: 'not-found', message: 'User not found.' });
      }
      return res.json({ user: toPublicUser(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// GET /api/admin/metrics (monitoring summary for GS / Advisor)
adminRouter.get(
  '/metrics',
  requireAuth,
  requireRole('gs', 'advisor'),
  async (_req, res, next) => {
    try {
      const { rows } = await query(`
        SELECT
          (SELECT COUNT(*)::int FROM users) AS total_users,
          (SELECT COUNT(*)::int FROM users WHERE approved = TRUE) AS approved_users,
          (SELECT COUNT(*)::int FROM users WHERE is_member = TRUE) AS paid_members,
          (SELECT COUNT(*)::int FROM posts WHERE status = 'live') AS live_posts,
          (SELECT COUNT(*)::int FROM posts WHERE status = 'pending') AS pending_posts,
          (SELECT COUNT(*)::int FROM events) AS total_events,
          (SELECT COUNT(*)::int FROM achievements WHERE status = 'live') AS live_achievements,
          (SELECT COUNT(*)::int FROM complaints WHERE status NOT IN ('resolved', 'dismissed')) AS open_complaints,
          (SELECT COUNT(*)::int FROM reports) AS open_reports,
          (SELECT COUNT(*)::int FROM refresh_tokens WHERE revoked_at IS NULL AND expires_at > NOW()) AS active_sessions
      `);
      return res.json({ metrics: rows[0] });
    } catch (err) {
      next(err);
    }
  },
);
