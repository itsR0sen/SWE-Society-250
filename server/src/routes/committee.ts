import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { pool as defaultPool } from '../db/pool.js';
import {
  authenticate,
  requireActive,
  requirePrimaryAdmin,
  requireRole,
  requireStepUp,
} from '../middleware/auth.js';
import {
  activateCommitteeTerm,
  createCommitteeTerm,
  getActiveCommittee,
  getCommitteeTermById,
  listCommitteePositions,
  listCommitteeTerms,
  replaceCommitteeMembers,
  updateCommitteeTerm,
} from '../services/committee.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

function getParam(req: Request, name: string): string {
  const val = req.params[name];
  return typeof val === 'string' ? val : '';
}

const router = Router();

router.get(
  '/positions',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const positions = await listCommitteePositions(getPool(req));
      res.status(200).json(positions);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/active',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const active = await getActiveCommittee(getPool(req));
      res.status(200).json(active);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/terms',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const terms = await listCommitteeTerms(getPool(req));
      res.status(200).json(terms);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/terms/:termId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const term = await getCommitteeTermById(getPool(req), getParam(req, 'termId'));
      res.status(200).json(term);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/terms',
  authenticate,
  requireActive,
  requireRole('admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const created = await createCommitteeTerm(getPool(req), req.user!.personId, req.body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/terms/:termId',
  authenticate,
  requireActive,
  requireRole('admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const updated = await updateCommitteeTerm(
        getPool(req),
        req.user!.personId,
        getParam(req, 'termId'),
        req.body,
      );
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.put(
  '/terms/:termId/members',
  authenticate,
  requireActive,
  requireRole('admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const updated = await replaceCommitteeMembers(
        getPool(req),
        req.user!.personId,
        getParam(req, 'termId'),
        req.body,
      );
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/terms/:termId/activate',
  authenticate,
  requireActive,
  requirePrimaryAdmin,
  requireStepUp,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const result = await activateCommitteeTerm(
        getPool(req),
        req.user!.personId,
        getParam(req, 'termId'),
        req.body,
      );
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
