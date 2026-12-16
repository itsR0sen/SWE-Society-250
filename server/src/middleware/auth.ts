import type { NextFunction, Request, RequestHandler, Response } from 'express';
import type pg from 'pg';
import { pool as defaultPool } from '../db/pool.js';
import { verifyAccessToken, verifyStepUpToken } from '../lib/crypto.js';
import { ForbiddenError, UnauthorizedError } from '../lib/errors.js';
import type { PersonKind, PersonRole, UserStatus } from '../lib/identity.js';

export const AUTH_GUARD_SYMBOL = Symbol('authGuard');

export type AuthGuardType = 'public' | 'authenticated';

export type GuardedRequestHandler = RequestHandler & {
  [AUTH_GUARD_SYMBOL]?: AuthGuardType;
  __authGuard?: AuthGuardType;
};

export interface AuthenticatedUser {
  userId: string;
  personId: string;
  email: string;
  kind: PersonKind;
  status: UserStatus;
  emailVerified: boolean;
  onboardingComplete: boolean;
  roles: PersonRole[];
  isPrimaryAdmin: boolean;
  isCommitteeMember: boolean;
  isPaidMember: boolean;
  memberCode: string | null;
  tokenVersion: number;
}

declare global {
  namespace Express {
    interface Request {
      user?: AuthenticatedUser;
    }
  }
}

function markGuard(fn: GuardedRequestHandler, guard: AuthGuardType): GuardedRequestHandler {
  fn[AUTH_GUARD_SYMBOL] = guard;
  fn.__authGuard = guard;
  return fn;
}

export function isAuthGuardMiddleware(fn: unknown): fn is GuardedRequestHandler {
  if (typeof fn !== 'function') {
    return false;
  }
  const candidate = fn as GuardedRequestHandler;
  return (
    candidate[AUTH_GUARD_SYMBOL] === 'public' ||
    candidate[AUTH_GUARD_SYMBOL] === 'authenticated' ||
    candidate.__authGuard === 'public' ||
    candidate.__authGuard === 'authenticated' ||
    candidate.name === 'publicRoute' ||
    candidate.name === 'authenticate' ||
    candidate.name === 'requireAuthenticated'
  );
}

export const publicRoute: GuardedRequestHandler = markGuard(function publicRoute(
  _req: Request,
  _res: Response,
  next: NextFunction,
): void {
  next();
}, 'public');

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

interface AuthDbRow {
  user_id: string;
  person_id: string;
  email: string;
  kind: PersonKind;
  status: UserStatus;
  email_verified: boolean;
  onboarding_complete: boolean;
  token_version: number;
  roles: PersonRole[] | null;
  is_primary_admin: boolean;
  is_committee_member: boolean;
  member_code: string | null;
  has_active_membership: boolean;
}

export const authenticate: GuardedRequestHandler = markGuard(async function authenticate(
  req: Request,
  _res: Response,
  next: NextFunction,
): Promise<void> {
  try {
    const authHeader = req.header('authorization');
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      throw new UnauthorizedError('unauthorized', 'Missing or invalid Authorization header.');
    }

    const token = authHeader.slice('Bearer '.length).trim();
    if (!token) {
      throw new UnauthorizedError('unauthorized', 'Missing bearer token.');
    }

    const payload = verifyAccessToken(token);
    const db = getPool(req);

    const result = await db.query<AuthDbRow>(
      `SELECT
         u.id AS user_id,
         u.person_id,
         u.email,
         p.kind,
         u.status,
         u.email_verified,
         u.onboarding_complete,
         u.token_version,
         COALESCE(
           (SELECT array_agg(pr.role ORDER BY pr.role)
            FROM person_roles pr
            WHERE pr.person_id = p.id),
           '{}'::text[]
         ) AS roles,
         EXISTS (
           SELECT 1 FROM society_state ss
           WHERE ss.id = 1 AND ss.primary_admin_person_id = p.id
         ) AS is_primary_admin,
         EXISTS (
           SELECT 1
           FROM committee_members cm
           JOIN committee_terms ct ON ct.id = cm.term_id
           WHERE cm.person_id = p.id AND ct.status = 'active'
         ) AS is_committee_member,
         m.member_code,
         (m.status = 'active' AND (m.paid_until IS NULL OR m.paid_until >= CURRENT_DATE)) AS has_active_membership
       FROM users u
       JOIN persons p ON p.id = u.person_id
       LEFT JOIN memberships m ON m.person_id = p.id
       WHERE u.id = $1`,
      [payload.sub],
    );

    const row = result.rows[0];
    if (!row) {
      throw new UnauthorizedError('unauthorized', 'Account not found.');
    }

    if (row.token_version !== payload.tv) {
      throw new UnauthorizedError('token_revoked', 'Session has been revoked. Please sign in again.');
    }

    if (row.status === 'suspended') {
      throw new ForbiddenError('account_suspended', 'Your account has been suspended.');
    }

    const isCommitteeMember = Boolean(row.is_committee_member);
    const isPaidMember = Boolean(row.has_active_membership) || isCommitteeMember;

    req.user = {
      userId: row.user_id,
      personId: row.person_id,
      email: row.email,
      kind: row.kind,
      status: row.status,
      emailVerified: row.email_verified,
      onboardingComplete: row.onboarding_complete,
      roles: (row.roles ?? []) as PersonRole[],
      isPrimaryAdmin: Boolean(row.is_primary_admin),
      isCommitteeMember,
      isPaidMember,
      memberCode: row.member_code,
      tokenVersion: row.token_version,
    };

    next();
  } catch (err) {
    next(err);
  }
}, 'authenticated');

export const requireAuthenticated: GuardedRequestHandler = authenticate;

export function requireVerified(req: Request, _res: Response, next: NextFunction): void {
  if (!req.user) {
    next(new UnauthorizedError('unauthorized', 'Authentication required.'));
    return;
  }
  if (!req.user.emailVerified) {
    next(new ForbiddenError('email_not_verified', 'Email verification is required.'));
    return;
  }
  next();
}

export function requireActive(req: Request, _res: Response, next: NextFunction): void {
  if (!req.user) {
    next(new UnauthorizedError('unauthorized', 'Authentication required.'));
    return;
  }
  if (!req.user.emailVerified) {
    next(new ForbiddenError('email_not_verified', 'Email verification is required.'));
    return;
  }
  if (req.user.status !== 'active') {
    next(new ForbiddenError('account_not_active', 'Account is pending approval or inactive.'));
    return;
  }
  next();
}

export function requireRole(...allowedRoles: PersonRole[]): RequestHandler {
  return function requireRoleMiddleware(req: Request, _res: Response, next: NextFunction): void {
    if (!req.user) {
      next(new UnauthorizedError('unauthorized', 'Authentication required.'));
      return;
    }
    if (req.user.status !== 'active') {
      next(new ForbiddenError('account_not_active', 'Account must be active.'));
      return;
    }
    const hasRole = allowedRoles.some((r) => req.user?.roles.includes(r));
    if (!hasRole) {
      next(new ForbiddenError('forbidden', 'Insufficient role permissions.'));
      return;
    }
    next();
  };
}

export function requirePrimaryAdmin(req: Request, _res: Response, next: NextFunction): void {
  if (!req.user) {
    next(new UnauthorizedError('unauthorized', 'Authentication required.'));
    return;
  }
  if (req.user.status !== 'active') {
    next(new ForbiddenError('account_not_active', 'Account must be active.'));
    return;
  }
  if (!req.user.isPrimaryAdmin) {
    next(new ForbiddenError('primary_admin_required', 'Only the primary admin (General Secretary) can perform this action.'));
    return;
  }
  next();
}

export function requireCommittee(req: Request, _res: Response, next: NextFunction): void {
  if (!req.user) {
    next(new UnauthorizedError('unauthorized', 'Authentication required.'));
    return;
  }
  if (req.user.status !== 'active') {
    next(new ForbiddenError('account_not_active', 'Account must be active.'));
    return;
  }
  const allowed =
    req.user.isCommitteeMember ||
    req.user.roles.includes('moderator') ||
    req.user.roles.includes('admin') ||
    req.user.roles.includes('advisor');
  if (!allowed) {
    next(new ForbiddenError('committee_required', 'Active committee or staff privileges required.'));
    return;
  }
  next();
}

export function requireMember(req: Request, _res: Response, next: NextFunction): void {
  if (!req.user) {
    next(new UnauthorizedError('unauthorized', 'Authentication required.'));
    return;
  }
  if (req.user.status !== 'active') {
    next(new ForbiddenError('account_not_active', 'Account must be active.'));
    return;
  }
  const allowed =
    req.user.kind === 'faculty' ||
    req.user.isPaidMember ||
    req.user.isCommitteeMember ||
    req.user.roles.includes('moderator') ||
    req.user.roles.includes('admin') ||
    req.user.roles.includes('advisor');
  if (!allowed) {
    next(new ForbiddenError('membership_required', 'Active paid membership is required.'));
    return;
  }
  next();
}

export function requireStepUp(req: Request, _res: Response, next: NextFunction): void {
  if (!req.user) {
    next(new UnauthorizedError('unauthorized', 'Authentication required.'));
    return;
  }
  const stepUpHeader = req.header('x-step-up')?.trim();
  if (!stepUpHeader) {
    next(new ForbiddenError('step_up_required', 'X-Step-Up header is required for this action.'));
    return;
  }

  try {
    const payload = verifyStepUpToken(stepUpHeader);
    if (payload.sub !== req.user.userId) {
      next(new ForbiddenError('step_up_required', 'Step-up token does not match current user.'));
      return;
    }
    next();
  } catch (err) {
    next(err);
  }
}
