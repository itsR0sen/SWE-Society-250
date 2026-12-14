import type pg from 'pg';
import { z } from 'zod';
import { ForbiddenError, NotFoundError } from '../lib/errors.js';
import { buildCursorPage, decodeCursor, type CursorPage } from '../lib/pagination.js';
import type { DbQueryable } from './audit.service.js';

export interface NotificationItem {
  id: string;
  type: string;
  title: string;
  body: string;
  entityType: string | null;
  entityId: string | null;
  readAt: string | null;
  createdAt: string;
}

export interface NotificationsPage extends CursorPage<NotificationItem> {
  unreadCount: number;
}

export interface CreateNotificationInput {
  recipientPersonId: string;
  type: string;
  title: string;
  body?: string;
  entityType?: string | null;
  entityId?: string | null;
}

interface NotificationRow {
  id: string;
  recipient_person_id: string;
  type: string;
  title: string;
  body: string;
  entity_type: string | null;
  entity_id: string | null;
  read_at: Date | string | null;
  created_at: Date | string;
}

const notificationCursorSchema = z.object({
  createdAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function mapNotificationRow(row: NotificationRow): NotificationItem {
  return {
    id: row.id,
    type: row.type,
    title: row.title,
    body: row.body,
    entityType: row.entity_type,
    entityId: row.entity_id,
    readAt: row.read_at ? toIso(row.read_at) : null,
    createdAt: toIso(row.created_at),
  };
}

export async function createNotification(
  db: DbQueryable,
  input: CreateNotificationInput,
): Promise<void> {
  await db.query(
    `INSERT INTO notifications (recipient_person_id, type, title, body, entity_type, entity_id)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [
      input.recipientPersonId,
      input.type,
      input.title,
      input.body ?? '',
      input.entityType ?? null,
      input.entityId ?? null,
    ],
  );
}

export async function listNotifications(
  db: pg.Pool,
  personId: string,
  params: { cursor?: string; limit: number },
): Promise<NotificationsPage> {
  const decoded = params.cursor
    ? decodeCursor(params.cursor, notificationCursorSchema)
    : null;

  const queryParams: unknown[] = [personId];
  let cursorClause = '';
  if (decoded) {
    queryParams.push(decoded.createdAt, decoded.id);
    cursorClause = `AND (created_at < $2::timestamptz OR (created_at = $2::timestamptz AND id < $3::uuid))`;
  }

  queryParams.push(params.limit + 1);
  const limitParam = `$${queryParams.length}`;

  const [rowsRes, unreadRes] = await Promise.all([
    db.query<NotificationRow>(
      `SELECT id, recipient_person_id, type, title, body, entity_type, entity_id, read_at, created_at
       FROM notifications
       WHERE recipient_person_id = $1
       ${cursorClause}
       ORDER BY created_at DESC, id DESC
       LIMIT ${limitParam}`,
      queryParams,
    ),
    db.query<{ cnt: number }>(
      `SELECT COUNT(*)::int AS cnt
       FROM notifications
       WHERE recipient_person_id = $1 AND read_at IS NULL`,
      [personId],
    ),
  ]);

  const mapped = rowsRes.rows.map(mapNotificationRow);
  const page = buildCursorPage(mapped, params.limit, (last) => ({
    createdAt: last.createdAt,
    id: last.id,
  }));

  return {
    ...page,
    unreadCount: unreadRes.rows[0]?.cnt ?? 0,
  };
}

export async function markNotificationRead(
  db: pg.Pool,
  personId: string,
  notificationId: string,
): Promise<NotificationItem> {
  const existing = await db.query<NotificationRow>(
    `SELECT id, recipient_person_id, type, title, body, entity_type, entity_id, read_at, created_at
     FROM notifications
     WHERE id = $1`,
    [notificationId],
  );
  const row = existing.rows[0];
  if (!row) {
    throw new NotFoundError('notification_not_found', 'Notification not found.');
  }
  if (row.recipient_person_id !== personId) {
    throw new ForbiddenError('forbidden', 'You cannot modify another user\'s notification.');
  }

  const updated = await db.query<NotificationRow>(
    `UPDATE notifications
     SET read_at = COALESCE(read_at, NOW())
     WHERE id = $1
     RETURNING id, recipient_person_id, type, title, body, entity_type, entity_id, read_at, created_at`,
    [notificationId],
  );
  return mapNotificationRow(updated.rows[0]!);
}

export async function markAllNotificationsRead(
  db: pg.Pool,
  personId: string,
): Promise<{ updatedCount: number }> {
  const result = await db.query(
    `UPDATE notifications
     SET read_at = NOW()
     WHERE recipient_person_id = $1 AND read_at IS NULL`,
    [personId],
  );
  return { updatedCount: result.rowCount ?? 0 };
}
