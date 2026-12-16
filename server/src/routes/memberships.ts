import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { pool as defaultPool } from '../db/pool.js';
import { authenticate, requireActive, requirePrimaryAdmin, requireRole } from '../middleware/auth.js';
import {
  createMembershipRequest,
  getMyMembership,
  listMembershipRequests,
  listMemberships,
  recordMembership,
  reviewMembershipRequest,
  updateMembership,
} from '../services/memberships.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

function getParam(req: Request, name: string): string {
  const val = req.params[name];
  return typeof val === 'string' ? val : '';
}

const router = Router();

router.get(
  '/me',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const summary = await getMyMembership(
        getPool(req),
        req.user!.personId,
        req.user!.isCommitteeMember,
      );
      res.status(200).json(summary);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/requests',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const created = await createMembershipRequest(
        getPool(req),
        req.user!.personId,
        req.user!.kind,
        req.body,
      );
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/requests',
  authenticate,
  requireActive,
  requirePrimaryAdmin,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const items = await listMembershipRequests(
        getPool(req),
        req.query as Record<string, unknown>,
      );
      res.status(200).json({ items });
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/requests/:requestId/review',
  authenticate,
  requireActive,
  requirePrimaryAdmin,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const updated = await reviewMembershipRequest(
        getPool(req),
        req.user!.personId,
        getParam(req, 'requestId'),
        req.body,
      );
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const page = await listMemberships(getPool(req), req.query as Record<string, unknown>);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const created = await recordMembership(getPool(req), req.user!.personId, req.body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/:membershipId',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const updated = await updateMembership(
        getPool(req),
        req.user!.personId,
        getParam(req, 'membershipId'),
        req.body,
      );
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
