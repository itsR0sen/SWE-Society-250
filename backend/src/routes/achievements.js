import express from 'express';
import { pool, query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const achievementsRouter = express.Router();

const COMMITTEE_ROLES = new Set(['committee', 'moderator', 'gs', 'advisor']);
const MODERATOR_ROLES = new Set(['moderator', 'gs', 'advisor']);
const VALID_CATEGORIES = new Set([
  'contest',
  'research',
  'job',
  'hackathon',
  'scholarship',
]);
const VALID_STATUSES = new Set(['pending', 'live', 'rejected', 'needs_edit']);

function mapAchievement(r) {
  return {
    id: r.id,
    title: r.title,
    people: r.people,
    category: r.category,
    date: new Date(r.achieved_date).toISOString(),
    description: r.description || '',
    imageUrl: r.image_url || null,
    status: r.status,
    featured: Boolean(r.featured),
    submittedBy: r.submitted_by,
  };
}

// GET /api/achievements (live)
achievementsRouter.get('/', requireAuth, requireApproved, async (_req, res, next) => {
  try {
    const { rows } = await query(
      `SELECT * FROM achievements
       WHERE status = 'live'
       ORDER BY featured DESC, achieved_date DESC`,
    );
    res.json({ achievements: rows.map(mapAchievement) });
  } catch (err) {
    next(err);
  }
});

// GET /api/achievements/pending (moderators+)
achievementsRouter.get(
  '/pending',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (_req, res, next) => {
    try {
      const { rows } = await query(
        `SELECT * FROM achievements WHERE status = 'pending' ORDER BY created_at ASC`,
      );
      res.json({ achievements: rows.map(mapAchievement) });
    } catch (err) {
      next(err);
    }
  },
);

// POST /api/achievements
achievementsRouter.post('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const isCommittee = COMMITTEE_ROLES.has(req.user.role);
    if (!req.user.is_member && !isCommittee) {
      throw new ApiError(
        403,
        'membership-required',
        'Paid society membership is required to submit achievements.',
      );
    }
    const b = req.body || {};
    const title = String(b.title || '').trim();
    const people = String(b.people || '').trim();
    const date = new Date(b.date);
    const category = VALID_CATEGORIES.has(b.category) ? b.category : 'contest';
    if (!title || !people || Number.isNaN(date.getTime())) {
      throw new ApiError(
        400,
        'invalid-input',
        'Title, people, and valid date are required.',
      );
    }
    const status = MODERATOR_ROLES.has(req.user.role) ? 'live' : 'pending';
    const { rows } = await query(
      `INSERT INTO achievements
         (title, people, category, achieved_date, description, image_url, status, featured, submitted_by)
       VALUES ($1, $2, $3, $4, $5, $6, $7, FALSE, $8)
       RETURNING *`,
      [
        title,
        people,
        category,
        date.toISOString().slice(0, 10),
        String(b.description || '').trim(),
        b.imageUrl ? String(b.imageUrl).trim() : null,
        status,
        req.user.uid,
      ],
    );
    res.status(201).json({ achievement: mapAchievement(rows[0]) });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/achievements/:id (moderators+)
achievementsRouter.patch(
  '/:id',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const existing = await client.query(
        'SELECT * FROM achievements WHERE id = $1',
        [req.params.id],
      );
      if (existing.rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Achievement not found.');
      }
      const cur = existing.rows[0];
      const status =
        req.body?.status && VALID_STATUSES.has(req.body.status)
          ? req.body.status
          : cur.status;
      const featured =
        typeof req.body?.featured === 'boolean'
          ? req.body.featured
          : cur.featured;

      if (featured) {
        await client.query('UPDATE achievements SET featured = FALSE WHERE featured = TRUE');
      }
      const { rows } = await client.query(
        'UPDATE achievements SET status = $1, featured = $2 WHERE id = $3 RETURNING *',
        [status, featured, req.params.id],
      );
      await client.query('COMMIT');
      res.json({ achievement: mapAchievement(rows[0]) });
    } catch (err) {
      await client.query('ROLLBACK');
      next(err);
    } finally {
      client.release();
    }
  },
);

// DELETE /api/achievements/:id (moderators+)
achievementsRouter.delete(
  '/:id',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const { rowCount } = await query('DELETE FROM achievements WHERE id = $1', [
        req.params.id,
      ]);
      if (rowCount === 0) {
        throw new ApiError(404, 'not-found', 'Achievement not found.');
      }
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);
