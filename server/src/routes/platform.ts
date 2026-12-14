import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { checkDbReady, pool as defaultPool } from '../db/pool.js';
import { ServiceUnavailableError } from '../lib/errors.js';
import { nfcTrimmedString } from '../lib/validation.js';
import {
  authenticate,
  publicRoute,
  requireActive,
  requirePrimaryAdmin,
  requireStepUp,
} from '../middleware/auth.js';
import { getPublicSettings, updateIdentitySettings } from '../services/settings.service.js';

const identitySettingsSchema = z
  .object({
    studentEmailDomain: nfcTrimmedString(3, 100)
      .transform((v) => v.toLowerCase())
      .optional(),
    studentDeptCode: z
      .string()
      .trim()
      .regex(/^\d{3}$/, 'studentDeptCode must be a 3-digit code.')
      .optional(),
    minSessionYear: z.number().int().min(2000).max(2100).optional(),
    rollMin: z.number().int().min(1).max(999).optional(),
    rollMax: z.number().int().min(1).max(999).optional(),
    facultyEmailDomain: nfcTrimmedString(3, 100)
      .transform((v) => v.toLowerCase())
      .optional(),
    facultyDeptCodes: z
      .array(
        z
          .string()
          .trim()
          .toLowerCase()
          .regex(/^[a-z]{2,10}$/, 'Each faculty dept code must be 2..10 lowercase letters.'),
      )
      .min(1)
      .max(20)
      .optional(),
    membershipFeeBdt: z.number().int().min(1).optional(),
    concernOverdueDays: z.number().int().min(1).optional(),
  })
  .strict();

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

const router = Router();

router.get('/healthz', publicRoute, (_req: Request, res: Response) => {
  res.status(200).json({
    status: 'ok',
    timestamp: new Date().toISOString(),
  });
});

router.get('/readyz', publicRoute, async (req: Request, res: Response, next: NextFunction) => {
  try {
    await checkDbReady(getPool(req));
    res.status(200).json({
      status: 'ready',
      database: 'ok',
      timestamp: new Date().toISOString(),
    });
  } catch {
    next(new ServiceUnavailableError('database_unavailable', 'Database connection check failed.'));
  }
});

router.get('/settings/public', publicRoute, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const settings = await getPublicSettings(getPool(req));
    res.status(200).json(settings);
  } catch (err) {
    next(err);
  }
});

router.put(
  '/settings/identity',
  authenticate,
  requireActive,
  requirePrimaryAdmin,
  requireStepUp,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const payload = identitySettingsSchema.parse(req.body);
      const updated = await updateIdentitySettings(getPool(req), req.user!.personId, payload);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
