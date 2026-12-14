import crypto from 'node:crypto';
import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const complaintsRouter = express.Router();

const VALID_ROUTES = new Set(['society', 'advisor']);
const VALID_STATUSES = new Set([
  'submitted',
  'under_review',
  'escalated',
  'resolved',
  'dismissed',
  'forwarded',
]);

function generateTrackingCode() {
  const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  const chunk = (len) => {
    const bytes = crypto.randomBytes(len);
    let out = '';
    for (let i = 0; i < len; i++) {
      out += chars[bytes[i] % chars.length];
    }
    return out;
  };
  return `SWE-${chunk(4)}-${chunk(4)}`;
}

function mapComplaint(r) {
  return {
    trackingCode: r.tracking_code,
    route: r.route,
    category: r.category,
    text: r.text,
    status: r.status,
    response: r.response || '',
    createdAt: new Date(r.created_at).toISOString(),
    updatedAt: new Date(r.updated_at).toISOString(),
  };
}

// POST /api/complaints (strictly anonymous — zero identity fields stored)
complaintsRouter.post('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const route = VALID_ROUTES.has(req.body?.route) ? req.body.route : 'society';
    const category = String(req.body?.category || 'Other').trim() || 'Other';
    const text = String(req.body?.text || '').trim();
    if (text.length < 10 || text.length > 2000) {
      throw new ApiError(
        400,
        'invalid-input',
        'Concern details must be between 10 and 2000 characters.',
      );
    }

    const trackingCode = generateTrackingCode();
    await query(
      `INSERT INTO complaints (tracking_code, route, category, text, status, response)
       VALUES ($1, $2, $3, $4, 'submitted', '')`,
      [trackingCode, route, category, text],
    );
    res.status(201).json({ trackingCode });
  } catch (err) {
    next(err);
  }
});

// GET /api/complaints/track/:code (anyone signed in holding the secret code)
complaintsRouter.get('/track/:code', requireAuth, async (req, res, next) => {
  try {
    const code = String(req.params.code || '').trim().toUpperCase();
    const { rows } = await query(
      'SELECT * FROM complaints WHERE tracking_code = $1',
      [code],
    );
    if (rows.length === 0) {
      throw new ApiError(404, 'not-found', 'No concern found for this tracking code.');
    }
    res.json({ complaint: mapComplaint(rows[0]) });
  } catch (err) {
    next(err);
  }
});

// GET /api/complaints (GS sees society route only; Advisor sees all routes)
complaintsRouter.get(
  '/',
  requireAuth,
  requireRole('gs', 'advisor'),
  async (req, res, next) => {
    try {
      const isAdvisor = req.user.role === 'advisor';
      const { rows } = isAdvisor
        ? await query('SELECT * FROM complaints ORDER BY created_at DESC')
        : await query(
            "SELECT * FROM complaints WHERE route = 'society' ORDER BY created_at DESC",
          );
      res.json({ complaints: rows.map(mapComplaint) });
    } catch (err) {
      next(err);
    }
  },
);

// PATCH /api/complaints/:code
complaintsRouter.patch(
  '/:code',
  requireAuth,
  requireRole('gs', 'advisor'),
  async (req, res, next) => {
    try {
      const code = String(req.params.code || '').trim().toUpperCase();
      const existingRes = await query(
        'SELECT * FROM complaints WHERE tracking_code = $1',
        [code],
      );
      if (existingRes.rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Concern not found.');
      }
      const existing = existingRes.rows[0];
      if (req.user.role === 'gs' && existing.route !== 'society') {
        throw new ApiError(
          403,
          'forbidden',
          'Advisor-only concerns cannot be modified by the GS.',
        );
      }

      const status =
        req.body?.status && VALID_STATUSES.has(req.body.status)
          ? req.body.status
          : existing.status;
      const route =
        req.body?.route && VALID_ROUTES.has(req.body.route)
          ? req.body.route
          : existing.route;
      const response =
        req.body?.response !== undefined
          ? String(req.body.response).trim()
          : existing.response;

      const { rows } = await query(
        `UPDATE complaints
         SET status = $1, route = $2, response = $3
         WHERE tracking_code = $4
         RETURNING *`,
        [status, route, response, code],
      );
      res.json({ complaint: mapComplaint(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);
