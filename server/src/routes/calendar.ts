import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import { parsePaginationQuery } from '../lib/pagination.js';
import { nfcTrimmedString, safeHttpsUrl, uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive, requireCommittee } from '../middleware/auth.js';
import {
  createCalendarEntry,
  deleteCalendarEntry,
  listCalendarEntries,
  updateCalendarEntry,
} from '../services/calendar.service.js';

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

const categoryEnum = z.enum(['exam', 'holiday', 'deadline', 'society']);

const listCalendarQuerySchema = z.object({
  from: isoDateSchema.optional(),
  to: isoDateSchema.optional(),
  category: categoryEnum.optional(),
});

const createCalendarSchema = z
  .object({
    entryDate: isoDateSchema,
    title: nfcTrimmedString(2, 200),
    category: categoryEnum,
    sourceUrl: safeHttpsUrl.nullable().optional(),
  })
  .strict();

const updateCalendarSchema = z
  .object({
    entryDate: isoDateSchema.optional(),
    title: nfcTrimmedString(2, 200).optional(),
    category: categoryEnum.optional(),
    sourceUrl: safeHttpsUrl.nullable().optional(),
  })
  .strict();

const router = Router();

router.get('/', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const query = listCalendarQuerySchema.parse({
      from: req.query.from,
      to: req.query.to,
      category: req.query.category,
    });
    const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
    const page = await listCalendarEntries(getPool(req), {
      from: query.from,
      to: query.to,
      category: query.category,
      ...pagination,
    });
    res.status(200).json(page);
  } catch (err) {
    next(err);
  }
});

router.post(
  '/',
  authenticate,
  requireActive,
  requireCommittee,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const body = createCalendarSchema.parse(req.body);
      const created = await createCalendarEntry(getPool(req), req.user!.personId, body);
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
  requireCommittee,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const id = uuidSchema.parse(req.params.id);
      const body = updateCalendarSchema.parse(req.body);
      const updated = await updateCalendarEntry(getPool(req), req.user!.personId, id, body);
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
  requireCommittee,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const id = uuidSchema.parse(req.params.id);
      await deleteCalendarEntry(getPool(req), req.user!.personId, id);
      res.status(204).send();
    } catch (err) {
      next(err);
    }
  },
);

export default router;
