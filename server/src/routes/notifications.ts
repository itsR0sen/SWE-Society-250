import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { pool as defaultPool } from '../db/pool.js';
import { parsePaginationQuery } from '../lib/pagination.js';
import { uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive } from '../middleware/auth.js';
import {
  listNotifications,
  markAllNotificationsRead,
  markNotificationRead,
} from '../services/notifications.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

const router = Router();

router.get('/', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
    const page = await listNotifications(getPool(req), req.user!.personId, pagination);
    res.status(200).json(page);
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/:id/read',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const id = uuidSchema.parse(req.params.id);
      const item = await markNotificationRead(getPool(req), req.user!.personId, id);
      res.status(200).json(item);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/read-all',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const result = await markAllNotificationsRead(getPool(req), req.user!.personId);
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
