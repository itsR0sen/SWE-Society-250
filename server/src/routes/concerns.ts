import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import { parsePaginationQuery } from '../lib/pagination.js';
import { nfcTrimmedString, uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive } from '../middleware/auth.js';
import type { RateLimiters } from '../middleware/rateLimit.js';
import {
  listConcernsInbox,
  submitAnonymousConcern,
  trackConcernByCode,
  updateConcern,
} from '../services/concerns.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

function concernsSubmitRateLimit(req: Request, res: Response, next: NextFunction): void {
  const limiters = req.app.locals.limiters as RateLimiters | undefined;
  if (limiters?.concernsSubmit) {
    limiters.concernsSubmit(req, res, next);
    return;
  }
  next();
}

const createConcernSchema = z
  .object({
    route: z.enum(['society', 'advisor']),
    category: nfcTrimmedString(2, 80),
    text: nfcTrimmedString(10, 2000),
  })
  .strict();

const listConcernsQuerySchema = z.object({
  status: z
    .enum(['submitted', 'under_review', 'escalated', 'resolved', 'dismissed', 'forwarded'])
    .optional(),
  route: z.enum(['society', 'advisor']).optional(),
});

const updateConcernSchema = z
  .object({
    status: z
      .enum(['submitted', 'under_review', 'escalated', 'resolved', 'dismissed', 'forwarded'])
      .optional(),
    route: z.literal('advisor').optional(),
    replyMessage: nfcTrimmedString(1, 2000).optional(),
  })
  .strict();

const trackingCodeParamSchema = nfcTrimmedString(1, 64);

const router = Router();

router.post(
  '/',
  authenticate,
  requireActive,
  concernsSubmitRateLimit,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const body = createConcernSchema.parse(req.body);
      const created = await submitAnonymousConcern(getPool(req), body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/track/:code',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const code = trackingCodeParamSchema.parse(req.params.code);
      const tracked = await trackConcernByCode(getPool(req), code);
      res.status(200).json(tracked);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const query = listConcernsQuerySchema.parse({
        status: req.query.status,
        route: req.query.route,
      });
      const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
      const page = await listConcernsInbox(getPool(req), req.user!, {
        status: query.status,
        route: query.route,
        ...pagination,
      });
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/:id',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const id = uuidSchema.parse(req.params.id);
      const body = updateConcernSchema.parse(req.body);
      const updated = await updateConcern(getPool(req), req.user!, id, body);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
