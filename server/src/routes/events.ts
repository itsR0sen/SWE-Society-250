import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import { parsePaginationQuery } from '../lib/pagination.js';
import { nfcTrimmedString, safeHttpsUrl, uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive, requireCommittee } from '../middleware/auth.js';
import {
  createEvent,
  deleteEvent,
  getEvent,
  listEvents,
  updateEvent,
} from '../services/events.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

const isoDateTimeSchema = z.string().datetime({ offset: true });

const createEventSchema = z
  .object({
    title: nfcTrimmedString(2, 200),
    startAt: isoDateTimeSchema,
    endsAt: isoDateTimeSchema.nullable().optional(),
    venue: nfcTrimmedString(0, 200).optional(),
    organizer: nfcTrimmedString(1, 150).optional(),
    description: nfcTrimmedString(0, 4000).optional(),
    coverUrl: safeHttpsUrl.nullable().optional(),
    registerUrl: safeHttpsUrl.nullable().optional(),
  })
  .strict();

const updateEventSchema = z
  .object({
    title: nfcTrimmedString(2, 200).optional(),
    startAt: isoDateTimeSchema.optional(),
    endsAt: isoDateTimeSchema.nullable().optional(),
    venue: nfcTrimmedString(0, 200).optional(),
    organizer: nfcTrimmedString(1, 150).optional(),
    description: nfcTrimmedString(0, 4000).optional(),
    coverUrl: safeHttpsUrl.nullable().optional(),
    registerUrl: safeHttpsUrl.nullable().optional(),
  })
  .strict();

const router = Router();

router.get('/', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
    const page = await listEvents(getPool(req), pagination);
    res.status(200).json(page);
  } catch (err) {
    next(err);
  }
});

router.get('/:id', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const id = uuidSchema.parse(req.params.id);
    const event = await getEvent(getPool(req), id);
    res.status(200).json(event);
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
      const body = createEventSchema.parse(req.body);
      const created = await createEvent(getPool(req), req.user!.personId, body);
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
      const body = updateEventSchema.parse(req.body);
      const updated = await updateEvent(getPool(req), req.user!.personId, id, body);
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
      await deleteEvent(getPool(req), req.user!.personId, id);
      res.status(204).send();
    } catch (err) {
      next(err);
    }
  },
);

export default router;
