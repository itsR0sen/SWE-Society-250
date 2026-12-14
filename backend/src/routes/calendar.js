import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const calendarRouter = express.Router();

const VALID_CATEGORIES = new Set(['exam', 'holiday', 'deadline', 'society']);

function mapEntry(r) {
  return {
    id: r.id,
    date: new Date(r.entry_date).toISOString(),
    title: r.title,
    category: r.category,
    sourceUrl: r.source_url || null,
  };
}

// GET /api/calendar
calendarRouter.get('/', requireAuth, requireApproved, async (_req, res, next) => {
  try {
    const { rows } = await query(
      'SELECT * FROM calendar_entries ORDER BY entry_date ASC',
    );
    res.json({ entries: rows.map(mapEntry) });
  } catch (err) {
    next(err);
  }
});

// POST /api/calendar
calendarRouter.post(
  '/',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const title = String(b.title || '').trim();
      const date = new Date(b.date);
      const category = VALID_CATEGORIES.has(b.category) ? b.category : 'society';
      if (!title || Number.isNaN(date.getTime())) {
        throw new ApiError(400, 'invalid-input', 'Valid title and date required.');
      }
      const { rows } = await query(
        `INSERT INTO calendar_entries (entry_date, title, category, source_url, created_by)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING *`,
        [
          date.toISOString().slice(0, 10),
          title,
          category,
          b.sourceUrl ? String(b.sourceUrl).trim() : null,
          req.user.uid,
        ],
      );
      res.status(201).json({ entry: mapEntry(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// PUT /api/calendar/:id
calendarRouter.put(
  '/:id',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const title = String(b.title || '').trim();
      const date = new Date(b.date);
      const category = VALID_CATEGORIES.has(b.category) ? b.category : 'society';
      if (!title || Number.isNaN(date.getTime())) {
        throw new ApiError(400, 'invalid-input', 'Valid title and date required.');
      }
      const { rows } = await query(
        `UPDATE calendar_entries
         SET entry_date = $1, title = $2, category = $3, source_url = $4
         WHERE id = $5
         RETURNING *`,
        [
          date.toISOString().slice(0, 10),
          title,
          category,
          b.sourceUrl ? String(b.sourceUrl).trim() : null,
          req.params.id,
        ],
      );
      if (rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Calendar entry not found.');
      }
      res.json({ entry: mapEntry(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// DELETE /api/calendar/:id
calendarRouter.delete(
  '/:id',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const { rowCount } = await query(
        'DELETE FROM calendar_entries WHERE id = $1',
        [req.params.id],
      );
      if (rowCount === 0) {
        throw new ApiError(404, 'not-found', 'Calendar entry not found.');
      }
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);
