import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const committeeRouter = express.Router();

const VALID_GROUPS = new Set(['Leadership', 'Secretaries']);

function mapMember(r) {
  return {
    id: r.id,
    uid: r.user_id || null,
    name: r.name,
    photoUrl: r.photo_url || '',
    role: r.role_title,
    group: r.group_name,
    session: r.session || '',
    order: Number(r.sort_order),
    responsibilities: Array.isArray(r.responsibilities) ? r.responsibilities : [],
    email: r.email || '',
    links: r.links || {},
  };
}

// GET /api/committee
committeeRouter.get('/', requireAuth, requireApproved, async (_req, res, next) => {
  try {
    const { rows } = await query(
      'SELECT * FROM committee_members ORDER BY sort_order ASC, name ASC',
    );
    res.json({ committee: rows.map(mapMember) });
  } catch (err) {
    next(err);
  }
});

// POST /api/committee
committeeRouter.post(
  '/',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const name = String(b.name || '').trim();
      const roleTitle = String(b.role || b.roleTitle || '').trim();
      if (!name || !roleTitle) {
        throw new ApiError(400, 'invalid-input', 'Name and role are required.');
      }
      const group = VALID_GROUPS.has(b.group) ? b.group : 'Leadership';
      const responsibilities = Array.isArray(b.responsibilities)
        ? b.responsibilities.map((s) => String(s).trim()).filter(Boolean)
        : [];
      const { rows } = await query(
        `INSERT INTO committee_members
           (user_id, name, photo_url, role_title, group_name, session, sort_order, responsibilities, email, links)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10::jsonb)
         RETURNING *`,
        [
          b.uid || null,
          name,
          String(b.photoUrl || '').trim(),
          roleTitle,
          group,
          String(b.session || '').trim(),
          Number.isFinite(Number(b.order)) ? Number(b.order) : 99,
          responsibilities,
          String(b.email || '').trim(),
          JSON.stringify(b.links && typeof b.links === 'object' ? b.links : {}),
        ],
      );
      res.status(201).json({ member: mapMember(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// PUT /api/committee/:id
committeeRouter.put(
  '/:id',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const b = req.body || {};
      const name = String(b.name || '').trim();
      const roleTitle = String(b.role || b.roleTitle || '').trim();
      if (!name || !roleTitle) {
        throw new ApiError(400, 'invalid-input', 'Name and role are required.');
      }
      const group = VALID_GROUPS.has(b.group) ? b.group : 'Leadership';
      const responsibilities = Array.isArray(b.responsibilities)
        ? b.responsibilities.map((s) => String(s).trim()).filter(Boolean)
        : [];
      const { rows } = await query(
        `UPDATE committee_members
         SET user_id = $1, name = $2, photo_url = $3, role_title = $4,
             group_name = $5, session = $6, sort_order = $7,
             responsibilities = $8, email = $9, links = $10::jsonb
         WHERE id = $11
         RETURNING *`,
        [
          b.uid || null,
          name,
          String(b.photoUrl || '').trim(),
          roleTitle,
          group,
          String(b.session || '').trim(),
          Number.isFinite(Number(b.order)) ? Number(b.order) : 99,
          responsibilities,
          String(b.email || '').trim(),
          JSON.stringify(b.links && typeof b.links === 'object' ? b.links : {}),
          req.params.id,
        ],
      );
      if (rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Committee member not found.');
      }
      res.json({ member: mapMember(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// DELETE /api/committee/:id
committeeRouter.delete(
  '/:id',
  requireAuth,
  requireRole('committee', 'moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const { rowCount } = await query(
        'DELETE FROM committee_members WHERE id = $1',
        [req.params.id],
      );
      if (rowCount === 0) {
        throw new ApiError(404, 'not-found', 'Committee member not found.');
      }
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);
