import express from 'express';
import { query } from '../db/pool.js';
import { requireApproved, requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const connectionsRouter = express.Router();

function makePairId(a, b) {
  return [a, b].sort().join('_');
}

function mapConnection(r) {
  return {
    id: r.pair_id,
    from: r.from_uid,
    to: r.to_uid,
    status: r.status,
  };
}

// GET /api/connections
connectionsRouter.get('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const { rows } = await query(
      `SELECT pair_id, from_uid, to_uid, status
       FROM connections
       WHERE from_uid = $1 OR to_uid = $1
       ORDER BY created_at DESC`,
      [req.user.uid],
    );
    res.json({ connections: rows.map(mapConnection) });
  } catch (err) {
    next(err);
  }
});

// POST /api/connections
connectionsRouter.post('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const toUid = String(req.body?.toUid || '').trim();
    if (!toUid || toUid === req.user.uid) {
      throw new ApiError(400, 'invalid-target', 'Invalid target user.');
    }
    const pairId = makePairId(req.user.uid, toUid);
    const { rows } = await query(
      `INSERT INTO connections (pair_id, from_uid, to_uid, status)
       VALUES ($1, $2, $3, 'pending')
       ON CONFLICT (pair_id) DO NOTHING
       RETURNING pair_id, from_uid, to_uid, status`,
      [pairId, req.user.uid, toUid],
    );
    if (rows.length === 0) {
      const existing = await query(
        'SELECT pair_id, from_uid, to_uid, status FROM connections WHERE pair_id = $1',
        [pairId],
      );
      return res.json({ connection: mapConnection(existing.rows[0]) });
    }
    res.status(201).json({ connection: mapConnection(rows[0]) });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/connections/:pairId/accept (recipient only)
connectionsRouter.patch(
  '/:pairId/accept',
  requireAuth,
  requireApproved,
  async (req, res, next) => {
    try {
      const { rows } = await query(
        `UPDATE connections
         SET status = 'accepted'
         WHERE pair_id = $1 AND to_uid = $2
         RETURNING pair_id, from_uid, to_uid, status`,
        [req.params.pairId, req.user.uid],
      );
      if (rows.length === 0) {
        throw new ApiError(
          404,
          'not-found',
          'Pending connection request not found.',
        );
      }
      res.json({ connection: mapConnection(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// DELETE /api/connections/:pairId
connectionsRouter.delete(
  '/:pairId',
  requireAuth,
  requireApproved,
  async (req, res, next) => {
    try {
      const { rowCount } = await query(
        `DELETE FROM connections
         WHERE pair_id = $1 AND (from_uid = $2 OR to_uid = $2)`,
        [req.params.pairId, req.user.uid],
      );
      if (rowCount === 0) {
        throw new ApiError(404, 'not-found', 'Connection not found.');
      }
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);
