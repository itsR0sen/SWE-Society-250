import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import {
  generateConcernTrackingCode,
  hashConcernTrackingCode,
  maskConcernTrackingCode,
} from '../lib/crypto.js';
import { BadRequestError, ForbiddenError, NotFoundError } from '../lib/errors.js';
import { decodeCursor, encodeCursor, type CursorPage } from '../lib/pagination.js';
import type { AuthenticatedUser } from '../middleware/auth.js';
import type { DbQueryable } from './audit.service.js';

export type ConcernRoute = 'society' | 'advisor';
export type ConcernStatus =
  | 'submitted'
  | 'under_review'
  | 'escalated'
  | 'resolved'
  | 'dismissed'
  | 'forwarded';
export type HandlerRoleLabel = 'General Secretary' | 'Faculty Advisor';

export interface ConcernReply {
  id: string;
  handlerRoleLabel: HandlerRoleLabel;
  message: string;
  createdAt: string;
}

export interface CreateConcernResult {
  trackingCode: string;
  trackingHint: string;
  route: ConcernRoute;
  category: string;
  status: ConcernStatus;
  createdAt: string;
}

export interface ConcernPublicTracking {
  trackingHint: string;
  route: ConcernRoute;
  category: string;
  status: ConcernStatus;
  isOverdue: boolean;
  replies: ConcernReply[];
  createdAt: string;
  updatedAt: string;
}

export interface ConcernAdminItem {
  id: string;
  trackingHint: string;
  route: ConcernRoute;
  category: string;
  text: string;
  status: ConcernStatus;
  isOverdue: boolean;
  escalatedAt: string | null;
  replies: ConcernReply[];
  createdAt: string;
  updatedAt: string;
}

interface ConcernRow {
  id: string;
  tracking_hint: string;
  route: ConcernRoute;
  category: string;
  text: string;
  status: ConcernStatus;
  is_overdue: boolean;
  escalated_at: Date | string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

interface ConcernReplyRow {
  id: string;
  concern_id: string;
  handler_role_label: HandlerRoleLabel;
  message: string;
  created_at: Date | string;
}

const concernCursorSchema = z.object({
  createdAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function mapReplyRow(row: ConcernReplyRow): ConcernReply {
  return {
    id: row.id,
    handlerRoleLabel: row.handler_role_label,
    message: row.message,
    createdAt: toIso(row.created_at),
  };
}

function mapAdminItem(row: ConcernRow, replies: ConcernReply[]): ConcernAdminItem {
  return {
    id: row.id,
    trackingHint: row.tracking_hint,
    route: row.route,
    category: row.category,
    text: row.text,
    status: row.status,
    isOverdue: Boolean(row.is_overdue),
    escalatedAt: row.escalated_at ? toIso(row.escalated_at) : null,
    replies,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

function assertConcernHandler(user: AuthenticatedUser): {
  isPrimaryAdmin: boolean;
  isAdvisor: boolean;
} {
  const isAdvisor = user.roles.includes('advisor');
  const isPrimaryAdmin = user.isPrimaryAdmin;
  if (!isPrimaryAdmin && !isAdvisor) {
    throw new ForbiddenError(
      'forbidden',
      'Only the General Secretary (Primary Admin) or Faculty Advisor can access concerns.',
    );
  }
  return { isPrimaryAdmin, isAdvisor };
}

async function loadRepliesByConcernIds(
  db: DbQueryable,
  concernIds: readonly string[],
): Promise<Map<string, ConcernReply[]>> {
  const map = new Map<string, ConcernReply[]>();
  if (concernIds.length === 0) {
    return map;
  }

  const res = await db.query<ConcernReplyRow>(
    `SELECT id, concern_id, handler_role_label, message, created_at
     FROM concern_replies
     WHERE concern_id = ANY($1::uuid[])
     ORDER BY created_at ASC, id ASC`,
    [concernIds],
  );

  for (const row of res.rows) {
    const list = map.get(row.concern_id) ?? [];
    list.push(mapReplyRow(row));
    map.set(row.concern_id, list);
  }
  return map;
}

// Strict anonymity: accepts NO userId, personId, email, IP, or User-Agent. Never writes audit_log.
export async function submitAnonymousConcern(
  db: pg.Pool,
  input: {
    route: ConcernRoute;
    category: string;
    text: string;
  },
): Promise<CreateConcernResult> {
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const trackingCode = generateConcernTrackingCode();
    const trackingHash = hashConcernTrackingCode(trackingCode);
    const trackingHint = maskConcernTrackingCode(trackingCode);

    try {
      const res = await db.query<{
        tracking_hint: string;
        route: ConcernRoute;
        category: string;
        status: ConcernStatus;
        created_at: Date | string;
      }>(
        `INSERT INTO concerns (tracking_hash, tracking_hint, route, category, text, status)
         VALUES ($1, $2, $3, $4, $5, 'submitted')
         RETURNING tracking_hint, route, category, status, created_at`,
        [trackingHash, trackingHint, input.route, input.category, input.text],
      );

      const row = res.rows[0]!;
      return {
        trackingCode,
        trackingHint: row.tracking_hint,
        route: row.route,
        category: row.category,
        status: row.status,
        createdAt: toIso(row.created_at),
      };
    } catch (err) {
      if (
        attempt < 2 &&
        typeof err === 'object' &&
        err !== null &&
        'code' in err &&
        (err as { code?: string }).code === '23505'
      ) {
        continue;
      }
      throw err;
    }
  }

  throw new Error('Failed to generate a unique concern tracking code.');
}

// Strict anonymity: looks up only by SHA-256 hash of tracking code; takes NO caller identity.
export async function trackConcernByCode(
  db: pg.Pool,
  rawCode: string,
): Promise<ConcernPublicTracking> {
  const trackingHash = hashConcernTrackingCode(rawCode);

  const res = await db.query<ConcernRow>(
    `SELECT
       c.id,
       c.tracking_hint,
       c.route,
       c.category,
       c.text,
       c.status,
       (c.status NOT IN ('resolved', 'dismissed')
        AND c.created_at <= NOW() - make_interval(days => s.concern_overdue_days)) AS is_overdue,
       c.escalated_at,
       c.created_at,
       c.updated_at
     FROM concerns c
     CROSS JOIN app_settings s
     WHERE s.id = 1 AND c.tracking_hash = $1`,
    [trackingHash],
  );

  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('concern_not_found', 'No concern found for that tracking code.');
  }

  const repliesMap = await loadRepliesByConcernIds(db, [row.id]);
  return {
    trackingHint: row.tracking_hint,
    route: row.route,
    category: row.category,
    status: row.status,
    isOverdue: Boolean(row.is_overdue),
    replies: repliesMap.get(row.id) ?? [],
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

export async function listConcernsInbox(
  db: pg.Pool,
  actor: AuthenticatedUser,
  params: {
    status?: ConcernStatus;
    route?: ConcernRoute;
    cursor?: string;
    limit: number;
  },
): Promise<CursorPage<ConcernAdminItem>> {
  const { isAdvisor } = assertConcernHandler(actor);

  if (!isAdvisor && params.route === 'advisor') {
    throw new ForbiddenError(
      'forbidden',
      'Only the Faculty Advisor can view advisor-routed concerns.',
    );
  }

  const effectiveRoute: ConcernRoute | undefined = isAdvisor ? params.route : 'society';
  const decoded = params.cursor ? decodeCursor(params.cursor, concernCursorSchema) : null;

  const queryParams: unknown[] = [];
  const conditions: string[] = ['s.id = 1'];

  if (effectiveRoute) {
    const idx = queryParams.push(effectiveRoute);
    conditions.push(`c.route = $${idx}`);
  }
  if (params.status) {
    const idx = queryParams.push(params.status);
    conditions.push(`c.status = $${idx}`);
  }
  if (decoded) {
    const createdIdx = queryParams.push(decoded.createdAt);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(c.created_at < $${createdIdx}::timestamptz OR (c.created_at = $${createdIdx}::timestamptz AND c.id < $${idIdx}::uuid))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<ConcernRow>(
    `SELECT
       c.id,
       c.tracking_hint,
       c.route,
       c.category,
       c.text,
       c.status,
       (c.status NOT IN ('resolved', 'dismissed')
        AND c.created_at <= NOW() - make_interval(days => s.concern_overdue_days)) AS is_overdue,
       c.escalated_at,
       c.created_at,
       c.updated_at
     FROM concerns c
     CROSS JOIN app_settings s
     WHERE ${conditions.join(' AND ')}
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const hasMore = res.rows.length > params.limit;
  const pageRows = hasMore ? res.rows.slice(0, params.limit) : res.rows;
  const repliesMap = await loadRepliesByConcernIds(
    db,
    pageRows.map((r) => r.id),
  );

  const items = pageRows.map((r) => mapAdminItem(r, repliesMap.get(r.id) ?? []));
  const last = items[items.length - 1];
  const nextCursor =
    hasMore && last !== undefined
      ? encodeCursor({ createdAt: last.createdAt, id: last.id })
      : null;

  return {
    items,
    nextCursor,
    hasMore,
  };
}

export async function updateConcern(
  pool: pg.Pool,
  actor: AuthenticatedUser,
  concernId: string,
  input: {
    status?: ConcernStatus;
    route?: 'advisor';
    replyMessage?: string;
  },
): Promise<ConcernAdminItem> {
  const { isAdvisor } = assertConcernHandler(actor);

  if (
    input.status === undefined &&
    input.route === undefined &&
    input.replyMessage === undefined
  ) {
    throw new BadRequestError(
      'empty_update',
      'At least one of status, route, or replyMessage must be provided.',
    );
  }

  return withTransaction(async (client) => {
    const existingRes = await client.query<{
      id: string;
      route: ConcernRoute;
      status: ConcernStatus;
    }>(
      `SELECT id, route, status
       FROM concerns
       WHERE id = $1
       FOR UPDATE`,
      [concernId],
    );

    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('concern_not_found', 'Concern not found.');
    }

    if (existing.route === 'advisor' && !isAdvisor) {
      throw new ForbiddenError(
        'forbidden',
        'Only the Faculty Advisor can update advisor-routed concerns.',
      );
    }

    const isEscalatingRoute = input.route === 'advisor' && existing.route === 'society';
    const nextRoute: ConcernRoute = input.route ?? existing.route;
    const nextStatus: ConcernStatus =
      input.status ?? (isEscalatingRoute ? 'escalated' : existing.status);
    const shouldSetEscalatedAt = isEscalatingRoute || nextStatus === 'escalated';

    await client.query(
      `UPDATE concerns
       SET route = $2,
           status = $3,
           escalated_at = CASE WHEN $4 THEN COALESCE(escalated_at, NOW()) ELSE escalated_at END
       WHERE id = $1`,
      [concernId, nextRoute, nextStatus, shouldSetEscalatedAt],
    );

    if (input.replyMessage !== undefined) {
      const handlerRoleLabel: HandlerRoleLabel = isAdvisor
        ? 'Faculty Advisor'
        : 'General Secretary';
      await client.query(
        `INSERT INTO concern_replies (concern_id, handler_role_label, message)
         VALUES ($1, $2, $3)`,
        [concernId, handlerRoleLabel, input.replyMessage],
      );
    }

    const updatedRes = await client.query<ConcernRow>(
      `SELECT
         c.id,
         c.tracking_hint,
         c.route,
         c.category,
         c.text,
         c.status,
         (c.status NOT IN ('resolved', 'dismissed')
          AND c.created_at <= NOW() - make_interval(days => s.concern_overdue_days)) AS is_overdue,
         c.escalated_at,
         c.created_at,
         c.updated_at
       FROM concerns c
       CROSS JOIN app_settings s
       WHERE s.id = 1 AND c.id = $1`,
      [concernId],
    );

    const repliesMap = await loadRepliesByConcernIds(client, [concernId]);
    return mapAdminItem(updatedRes.rows[0]!, repliesMap.get(concernId) ?? []);
  }, pool);
}
