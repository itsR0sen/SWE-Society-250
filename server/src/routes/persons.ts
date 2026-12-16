import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { pool as defaultPool } from '../db/pool.js';
import { createMailer, type Mailer } from '../lib/mailer.js';
import { BadRequestError, ForbiddenError } from '../lib/errors.js';
import {
  authenticate,
  requireActive,
  requirePrimaryAdmin,
  requireRole,
  requireStepUp,
} from '../middleware/auth.js';
import {
  approveAlumniPerson,
  createPerson,
  getDirectoryPerson,
  grantPersonRole,
  importPersonsCsv,
  listDirectoryAlumni,
  listDirectoryFaculty,
  listDirectoryMembers,
  listPersonsAdmin,
  revokePersonRole,
  roleGrantSchema,
  roleParamSchema,
  updatePerson,
} from '../services/persons.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

const fallbackMailer = createMailer();
function getMailer(req: Request): Mailer {
  return (req.app.locals.mailer as Mailer | undefined) ?? fallbackMailer;
}

function getParam(req: Request, name: string): string {
  const val = req.params[name];
  return typeof val === 'string' ? val : '';
}

const router = Router();

router.get(
  '/directory/members',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const page = await listDirectoryMembers(getPool(req), req.query as Record<string, unknown>);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/directory/alumni',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const page = await listDirectoryAlumni(getPool(req), req.query as Record<string, unknown>);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/directory/faculty',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const page = await listDirectoryFaculty(getPool(req), req.query as Record<string, unknown>);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/directory/people/:personId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const person = await getDirectoryPerson(
        getPool(req),
        req.user!.personId,
        getParam(req, 'personId'),
      );
      res.status(200).json(person);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/persons',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const page = await listPersonsAdmin(
        getPool(req),
        req.user!.roles,
        req.query as Record<string, unknown>,
      );
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/persons',
  authenticate,
  requireActive,
  requireRole('admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const created = await createPerson(getPool(req), req.user!.personId, req.body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/persons/import',
  authenticate,
  requireActive,
  requireRole('admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const dryRunRaw = req.query.dryRun;
      let dryRun = true;
      if (dryRunRaw !== undefined && dryRunRaw !== '') {
        if (dryRunRaw === 'true') {
          dryRun = true;
        } else if (dryRunRaw === 'false') {
          dryRun = false;
        } else {
          throw new BadRequestError('validation_error', 'Query parameter "dryRun" must be true or false.');
        }
      }
      const kindRaw = typeof req.query.kind === 'string' ? req.query.kind.trim().toLowerCase() : undefined;
      let targetKind: 'student' | 'faculty' | 'alumni' | undefined;
      if (kindRaw !== undefined && kindRaw !== '') {
        if (kindRaw === 'student' || kindRaw === 'faculty' || kindRaw === 'alumni') {
          targetKind = kindRaw;
        } else {
          throw new BadRequestError('validation_error', 'Query parameter "kind" must be student, faculty, or alumni.');
        }
      }
      const isTextCsv = Boolean(req.is('text/csv'));
      const result = await importPersonsCsv(
        getPool(req),
        req.user!.personId,
        req.body,
        isTextCsv,
        dryRun,
        targetKind,
        getMailer(req),
      );
      res.status(200).json(result);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/persons/:personId',
  authenticate,
  requireActive,
  requireRole('admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const updated = await updatePerson(
        getPool(req),
        req.user!.personId,
        getParam(req, 'personId'),
        req.body,
      );
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/persons/:personId/approve',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const updated = await approveAlumniPerson(
        getPool(req),
        req.user!.personId,
        getParam(req, 'personId'),
        req.body,
      );
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

function authorizeRoleMutation(
  req: Request,
  res: Response,
  next: NextFunction,
  role: 'admin' | 'moderator' | 'advisor',
): void {
  if (role === 'moderator') {
    if (!req.user!.roles.includes('admin')) {
      next(new ForbiddenError('forbidden', 'Admin privileges required to manage moderator role.'));
      return;
    }
    next();
    return;
  }

  requirePrimaryAdmin(req, res, (err) => {
    if (err) {
      next(err);
      return;
    }
    requireStepUp(req, res, next);
  });
}

router.post(
  '/persons/:personId/roles',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { role } = roleGrantSchema.parse(req.body);
      authorizeRoleMutation(req, res, async (authErr) => {
        if (authErr) {
          next(authErr);
          return;
        }
        try {
          const updated = await grantPersonRole(
            getPool(req),
            req.user!.personId,
            getParam(req, 'personId'),
            role,
          );
          res.status(200).json(updated);
        } catch (err) {
          next(err);
        }
      }, role);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/persons/:personId/roles/:role',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const role = roleParamSchema.parse(req.params.role);
      authorizeRoleMutation(req, res, async (authErr) => {
        if (authErr) {
          next(authErr);
          return;
        }
        try {
          const updated = await revokePersonRole(
            getPool(req),
            req.user!.personId,
            getParam(req, 'personId'),
            role,
          );
          res.status(200).json(updated);
        } catch (err) {
          next(err);
        }
      }, role);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
