import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import { nfcTrimmedString, uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive } from '../middleware/auth.js';
import {
  acceptConnectionRequest,
  createConnectionRequest,
  deleteConnection,
  listConnections,
} from '../services/connections.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

const listConnectionsQuerySchema = z
  .object({
    status: z.enum(['pending', 'accepted']).optional(),
  })
  .strict();

const createConnectionSchema = z
  .object({
    toPersonId: uuidSchema,
  })
  .strict();

const pairIdSchema = nfcTrimmedString(3, 100);

const router = Router();

router.get('/', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const query = listConnectionsQuerySchema.parse(req.query);
    const items = await listConnections(getPool(req), req.user!.personId, query.status);
    res.status(200).json(items);
  } catch (err) {
    next(err);
  }
});

router.post('/', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const body = createConnectionSchema.parse(req.body);
    const created = await createConnectionRequest(getPool(req), req.user!.personId, body.toPersonId);
    res.status(201).json(created);
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/:pairId/accept',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const pairId = pairIdSchema.parse(req.params.pairId);
      const updated = await acceptConnectionRequest(getPool(req), req.user!.personId, pairId);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/:pairId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const pairId = pairIdSchema.parse(req.params.pairId);
      await deleteConnection(getPool(req), req.user!.personId, pairId);
      res.status(204).send();
    } catch (err) {
      next(err);
    }
  },
);

export default router;
