import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const eventsRouter = express.Router();

function mapEvent(r) {
  return {
    id: r.id,
    title: r.title,
    startAt: new Date(r.start_at).toISOString(),
    venue: r.venue || '',
    organizer: r.organizer || '',
    description: r.description || '',
    coverUrl: r.cover_url || null,
    registerUrl: r.register_url || null,
  };
}

// GET /api/events
eventsRouter.get('/', requireAuth, requireApproved, async (_req, res, next) => {
  try {
    const { rows } = await query('SELECT * FROM events ORDER BY start_at ASC');
    res.json({ events: rows.map(mapEvent) });
  } catch (err) {
    next(err);
  }
});

// POST /api/events
eventsRouter.post(
  '/',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const title = String(b.title || '').trim();
      const startAt = new Date(b.startAt);
      if (!title || Number.isNaN(startAt.getTime())) {
        throw new ApiError(
          400,
          'invalid-input',
          'Valid event title and start date/time are required.',
        );
      }
      const { rows } = await query(
        `INSERT INTO events
           (title, start_at, venue, organizer, description, cover_url, register_url, created_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
         RETURNING *`,
        [
          title,
          startAt.toISOString(),
          String(b.venue || '').trim(),
          String(b.organizer || 'SUST SWE Society').trim(),
          String(b.description || '').trim(),
          b.coverUrl ? String(b.coverUrl).trim() : null,
          b.registerUrl ? String(b.registerUrl).trim() : null,
          req.user.uid,
        ],
      );
      res.status(201).json({ event: mapEvent(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// PUT /api/events/:id
eventsRouter.put(
  '/:id',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const title = String(b.title || '').trim();
      const startAt = new Date(b.startAt);
      if (!title || Number.isNaN(startAt.getTime())) {
        throw new ApiError(
          400,
          'invalid-input',
          'Valid event title and start date/time are required.',
        );
      }
      const { rows } = await query(
        `UPDATE events
         SET title = $1, start_at = $2, venue = $3, organizer = $4,
             description = $5, cover_url = $6, register_url = $7
         WHERE id = $8
         RETURNING *`,
        [
          title,
          startAt.toISOString(),
          String(b.venue || '').trim(),
          String(b.organizer || 'SUST SWE Society').trim(),
          String(b.description || '').trim(),
          b.coverUrl ? String(b.coverUrl).trim() : null,
          b.registerUrl ? String(b.registerUrl).trim() : null,
          req.params.id,
        ],
      );
      if (rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Event not found.');
      }
      res.json({ event: mapEvent(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// DELETE /api/events/:id
eventsRouter.delete(
  '/:id',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const { rowCount } = await query('DELETE FROM events WHERE id = $1', [
        req.params.id,
      ]);
      if (rowCount === 0) {
        throw new ApiError(404, 'not-found', 'Event not found.');
      }
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);
