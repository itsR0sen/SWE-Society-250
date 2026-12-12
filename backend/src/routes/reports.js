import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const reportsRouter = express.Router();

function mapReport(r) {
  return {
    id: r.id,
    targetPath: r.target_path,
    targetPreview: r.target_preview || '',
    reason: r.reason,
    createdAt: new Date(r.created_at).toISOString(),
  };
}

// POST /api/reports
reportsRouter.post('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const targetPath = String(req.body?.targetPath || '').trim();
    const targetPreview = String(req.body?.targetPreview || '').trim().slice(0, 200);
    const reason = String(req.body?.reason || '').trim();
    if (!targetPath || !reason) {
      throw new ApiError(400, 'invalid-input', 'Target path and reason are required.');
    }
    const { rows } = await query(
      `INSERT INTO reports (target_path, target_preview, reason, reported_by)
       VALUES ($1, $2, $3, $4)
       RETURNING *`,
      [targetPath, targetPreview, reason, req.user.uid],
    );
    res.status(201).json({ report: mapReport(rows[0]) });
  } catch (err) {
    next(err);
  }
});

// GET /api/reports (moderators+)
reportsRouter.get(
  '/',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (_req, res, next) => {
    try {
      const { rows } = await query(
        'SELECT * FROM reports ORDER BY created_at DESC',
      );
      res.json({ reports: rows.map(mapReport) });
    } catch (err) {
      next(err);
    }
  },
);

// DELETE /api/reports/:id (moderators+)
reportsRouter.delete(
  '/:id',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const { rowCount } = await query('DELETE FROM reports WHERE id = $1', [
        req.params.id,
      ]);
      if (rowCount === 0) {
        throw new ApiError(404, 'not-found', 'Report not found.');
      }
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);
