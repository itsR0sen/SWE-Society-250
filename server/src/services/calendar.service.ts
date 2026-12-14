import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import { NotFoundError } from '../lib/errors.js';
import { buildCursorPage, decodeCursor, type CursorPage } from '../lib/pagination.js';
import { recordAuditLog } from './audit.service.js';

export type CalendarCategory = 'exam' | 'holiday' | 'deadline' | 'society';

export interface CalendarEntry {
  id: string;
  entryDate: string;
  title: string;
  category: CalendarCategory;
  sourceUrl: string | null;
  createdAt: string;
  updatedAt: string;
}

interface CalendarRow {
  id: string;
  entry_date: string;
  title: string;
  category: CalendarCategory;
  source_url: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

const calendarCursorSchema = z.object({
  entryDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  id: z.string().uuid(),
});

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function mapCalendarRow(row: CalendarRow): CalendarEntry {
  return {
    id: row.id,
    entryDate: row.entry_date,
    title: row.title,
    category: row.category,
    sourceUrl: row.source_url,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

export async function listCalendarEntries(
  db: pg.Pool,
  params: {
    from?: string;
    to?: string;
    category?: CalendarCategory;
    cursor?: string;
    limit: number;
  },
): Promise<CursorPage<CalendarEntry>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, calendarCursorSchema) : null;
  const queryParams: unknown[] = [];
  const conditions: string[] = [];

  if (params.from) {
    const idx = queryParams.push(params.from);
    conditions.push(`entry_date >= $${idx}::date`);
  }
  if (params.to) {
    const idx = queryParams.push(params.to);
    conditions.push(`entry_date <= $${idx}::date`);
  }
  if (params.category) {
    const idx = queryParams.push(params.category);
    conditions.push(`category = $${idx}`);
  }
  if (decoded) {
    const dateIdx = queryParams.push(decoded.entryDate);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(entry_date > $${dateIdx}::date OR (entry_date = $${dateIdx}::date AND id > $${idIdx}::uuid))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);
  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const res = await db.query<CalendarRow>(
    `SELECT id, TO_CHAR(entry_date, 'YYYY-MM-DD') AS entry_date, title, category,
            source_url, created_at, updated_at
     FROM calendar_entries
     ${whereClause}
     ORDER BY entry_date ASC, id ASC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapCalendarRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    entryDate: last.entryDate,
    id: last.id,
  }));
}

export async function createCalendarEntry(
  pool: pg.Pool,
  actorPersonId: string,
  input: {
    entryDate: string;
    title: string;
    category: CalendarCategory;
    sourceUrl?: string | null;
  },
): Promise<CalendarEntry> {
  return withTransaction(async (client) => {
    const res = await client.query<CalendarRow>(
      `INSERT INTO calendar_entries (entry_date, title, category, source_url, created_by_person_id)
       VALUES ($1::date, $2, $3, $4, $5)
       RETURNING id, TO_CHAR(entry_date, 'YYYY-MM-DD') AS entry_date, title, category,
                 source_url, created_at, updated_at`,
      [input.entryDate, input.title, input.category, input.sourceUrl ?? null, actorPersonId],
    );
    const created = mapCalendarRow(res.rows[0]!);

    await recordAuditLog(client, {
      actorPersonId,
      action: 'calendar.create',
      targetType: 'calendar_entry',
      targetId: created.id,
      metadata: { title: created.title, category: created.category },
    });

    return created;
  }, pool);
}

export async function updateCalendarEntry(
  pool: pg.Pool,
  actorPersonId: string,
  entryId: string,
  input: {
    entryDate?: string;
    title?: string;
    category?: CalendarCategory;
    sourceUrl?: string | null;
  },
): Promise<CalendarEntry> {
  return withTransaction(async (client) => {
    const existingRes = await client.query<CalendarRow>(
      `SELECT id, TO_CHAR(entry_date, 'YYYY-MM-DD') AS entry_date, title, category,
              source_url, created_at, updated_at
       FROM calendar_entries
       WHERE id = $1
       FOR UPDATE`,
      [entryId],
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('calendar_entry_not_found', 'Calendar entry not found.');
    }

    const updatedRes = await client.query<CalendarRow>(
      `UPDATE calendar_entries
       SET entry_date = $2::date,
           title = $3,
           category = $4,
           source_url = $5
       WHERE id = $1
       RETURNING id, TO_CHAR(entry_date, 'YYYY-MM-DD') AS entry_date, title, category,
                 source_url, created_at, updated_at`,
      [
        entryId,
        input.entryDate ?? existing.entry_date,
        input.title ?? existing.title,
        input.category ?? existing.category,
        input.sourceUrl === undefined ? existing.source_url : input.sourceUrl,
      ],
    );

    const updated = mapCalendarRow(updatedRes.rows[0]!);

    await recordAuditLog(client, {
      actorPersonId,
      action: 'calendar.update',
      targetType: 'calendar_entry',
      targetId: entryId,
      metadata: { updatedFields: Object.keys(input) },
    });

    return updated;
  }, pool);
}

export async function deleteCalendarEntry(
  pool: pg.Pool,
  actorPersonId: string,
  entryId: string,
): Promise<void> {
  await withTransaction(async (client) => {
    const res = await client.query<{ id: string }>(
      `DELETE FROM calendar_entries WHERE id = $1 RETURNING id`,
      [entryId],
    );
    if (!res.rows[0]) {
      throw new NotFoundError('calendar_entry_not_found', 'Calendar entry not found.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'calendar.delete',
      targetType: 'calendar_entry',
      targetId: entryId,
    });
  }, pool);
}
