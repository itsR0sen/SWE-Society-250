import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import { parsePaginationQuery } from '../lib/pagination.js';
import { nfcTrimmedString, safeHttpsUrl, uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive, requireMember, requireRole } from '../middleware/auth.js';
import {
  createAchievement,
  deleteAchievement,
  listLiveAchievements,
  listPendingAchievements,
  updateAchievement,
} from '../services/achievements.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

function isValidIsoDate(val: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(val)) {
    return false;
  }
  const d = new Date(`${val}T00:00:00Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === val;
}

const isoDateSchema = z
  .string()
  .trim()
  .refine(isValidIsoDate, { message: 'Must be a valid YYYY-MM-DD date.' });

const categoryEnum = z.enum(['contest', 'research', 'job', 'hackathon', 'scholarship']);

const listAchievementsQuerySchema = z.object({
  category: categoryEnum.optional(),
});

const createAchievementSchema = z
  .object({
    title: nfcTrimmedString(2, 200),
    people: nfcTrimmedString(2, 300),
    category: categoryEnum,
    achievedDate: isoDateSchema,
    description: nfcTrimmedString(0, 2000).optional(),
    imageUrl: safeHttpsUrl.nullable().optional(),
  })
  .strict();

const updateAchievementSchema = z
  .object({
    title: nfcTrimmedString(2, 200).optional(),
    people: nfcTrimmedString(2, 300).optional(),
    category: categoryEnum.optional(),
    achievedDate: isoDateSchema.optional(),
    description: nfcTrimmedString(0, 2000).optional(),
    imageUrl: safeHttpsUrl.nullable().optional(),
    status: z.enum(['pending', 'live', 'rejected', 'needs_edit']).optional(),
    featured: z.boolean().optional(),
  })
  .strict();

const router = Router();

router.get('/', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const query = listAchievementsQuerySchema.parse({ category: req.query.category });
    const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
    const page = await listLiveAchievements(getPool(req), {
      category: query.category,
      ...pagination,
    });
    res.status(200).json(page);
  } catch (err) {
    next(err);
  }
});

router.get(
  '/pending',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
      const page = await listPendingAchievements(getPool(req), pagination);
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
  requireMember,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const body = createAchievementSchema.parse(req.body);
      const created = await createAchievement(getPool(req), req.user!, body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/:id',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const id = uuidSchema.parse(req.params.id);
      const body = updateAchievementSchema.parse(req.body);
      const updated = await updateAchievement(getPool(req), req.user!.personId, id, body);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/:id',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const id = uuidSchema.parse(req.params.id);
      await deleteAchievement(getPool(req), req.user!, id);
      res.status(204).send();
    } catch (err) {
      next(err);
    }
  },
);

export default router;
