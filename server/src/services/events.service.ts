import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import { BadRequestError, NotFoundError } from '../lib/errors.js';
import { buildCursorPage, decodeCursor, type CursorPage } from '../lib/pagination.js';
import { recordAuditLog } from './audit.service.js';

export interface EventItem {
  id: string;
  title: string;
  startAt: string;
  endsAt: string | null;
  venue: string;
  organizer: string;
  description: string;
  coverUrl: string | null;
  registerUrl: string | null;
  createdAt: string;
  updatedAt: string;
}

interface EventRow {
  id: string;
  title: string;
  start_at: Date | string;
  ends_at: Date | string | null;
  venue: string;
  organizer: string;
  description: string;
  cover_url: string | null;
  register_url: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

const eventCursorSchema = z.object({
  startAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function mapEventRow(row: EventRow): EventItem {
  return {
    id: row.id,
    title: row.title,
    startAt: toIso(row.start_at),
    endsAt: row.ends_at ? toIso(row.ends_at) : null,
    venue: row.venue,
    organizer: row.organizer,
    description: row.description,
    coverUrl: row.cover_url,
    registerUrl: row.register_url,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

export async function listEvents(
  db: pg.Pool,
  params: { cursor?: string; limit: number },
): Promise<CursorPage<EventItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, eventCursorSchema) : null;
  const queryParams: unknown[] = [];
  let cursorClause = '';

  if (decoded) {
    queryParams.push(decoded.startAt, decoded.id);
    cursorClause = `WHERE (start_at > $1::timestamptz OR (start_at = $1::timestamptz AND id > $2::uuid))`;
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<EventRow>(
    `SELECT id, title, start_at, ends_at, venue, organizer, description,
            cover_url, register_url, created_at, updated_at
     FROM events
     ${cursorClause}
     ORDER BY start_at ASC, id ASC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapEventRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    startAt: last.startAt,
    id: last.id,
  }));
}

export async function getEvent(db: pg.Pool, eventId: string): Promise<EventItem> {
  const res = await db.query<EventRow>(
    `SELECT id, title, start_at, ends_at, venue, organizer, description,
            cover_url, register_url, created_at, updated_at
     FROM events
     WHERE id = $1`,
    [eventId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('event_not_found', 'Event not found.');
  }
  return mapEventRow(row);
}

export async function createEvent(
  pool: pg.Pool,
  actorPersonId: string,
  input: {
    title: string;
    startAt: string;
    endsAt?: string | null;
    venue?: string;
    organizer?: string;
    description?: string;
    coverUrl?: string | null;
    registerUrl?: string | null;
  },
): Promise<EventItem> {
  if (input.endsAt && new Date(input.endsAt).getTime() < new Date(input.startAt).getTime()) {
    throw new BadRequestError('invalid_date_range', 'endsAt must be after or equal to startAt.');
  }

  return withTransaction(async (client) => {
    const res = await client.query<EventRow>(
      `INSERT INTO events (
         title, start_at, ends_at, venue, organizer, description,
         cover_url, register_url, created_by_person_id
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
       RETURNING id, title, start_at, ends_at, venue, organizer, description,
                 cover_url, register_url, created_at, updated_at`,
      [
        input.title,
        input.startAt,
        input.endsAt ?? null,
        input.venue ?? '',
        input.organizer ?? 'SUST SWE Society',
        input.description ?? '',
        input.coverUrl ?? null,
        input.registerUrl ?? null,
        actorPersonId,
      ],
    );
    const created = mapEventRow(res.rows[0]!);

    await recordAuditLog(client, {
      actorPersonId,
      action: 'event.create',
      targetType: 'event',
      targetId: created.id,
      metadata: { title: created.title },
    });

    return created;
  }, pool);
}

export async function updateEvent(
  pool: pg.Pool,
  actorPersonId: string,
  eventId: string,
  input: {
    title?: string;
    startAt?: string;
    endsAt?: string | null;
    venue?: string;
    organizer?: string;
    description?: string;
    coverUrl?: string | null;
    registerUrl?: string | null;
  },
): Promise<EventItem> {
  return withTransaction(async (client) => {
    const existingRes = await client.query<EventRow>(
      `SELECT id, title, start_at, ends_at, venue, organizer, description,
              cover_url, register_url, created_at, updated_at
       FROM events
       WHERE id = $1
       FOR UPDATE`,
      [eventId],
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('event_not_found', 'Event not found.');
    }

    const nextStartAt = input.startAt ?? toIso(existing.start_at);
    const nextEndsAt =
      input.endsAt === undefined
        ? existing.ends_at
          ? toIso(existing.ends_at)
          : null
        : input.endsAt;

    if (nextEndsAt && new Date(nextEndsAt).getTime() < new Date(nextStartAt).getTime()) {
      throw new BadRequestError('invalid_date_range', 'endsAt must be after or equal to startAt.');
    }

    const updatedRes = await client.query<EventRow>(
      `UPDATE events
       SET title = $2,
           start_at = $3,
           ends_at = $4,
           venue = $5,
           organizer = $6,
           description = $7,
           cover_url = $8,
           register_url = $9
       WHERE id = $1
       RETURNING id, title, start_at, ends_at, venue, organizer, description,
                 cover_url, register_url, created_at, updated_at`,
      [
        eventId,
        input.title ?? existing.title,
        nextStartAt,
        nextEndsAt,
        input.venue ?? existing.venue,
        input.organizer ?? existing.organizer,
        input.description ?? existing.description,
        input.coverUrl === undefined ? existing.cover_url : input.coverUrl,
        input.registerUrl === undefined ? existing.register_url : input.registerUrl,
      ],
    );

    const updated = mapEventRow(updatedRes.rows[0]!);

    await recordAuditLog(client, {
      actorPersonId,
      action: 'event.update',
      targetType: 'event',
      targetId: eventId,
      metadata: { updatedFields: Object.keys(input) },
    });

    return updated;
  }, pool);
}

export async function deleteEvent(
  pool: pg.Pool,
  actorPersonId: string,
  eventId: string,
): Promise<void> {
  await withTransaction(async (client) => {
    const res = await client.query<{ id: string }>(
      `DELETE FROM events WHERE id = $1 RETURNING id`,
      [eventId],
    );
    if (!res.rows[0]) {
      throw new NotFoundError('event_not_found', 'Event not found.');
    }
    await recordAuditLog(client, {
      actorPersonId,
      action: 'event.delete',
      targetType: 'event',
      targetId: eventId,
    });
  }, pool);
}
