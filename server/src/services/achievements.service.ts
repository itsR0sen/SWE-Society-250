import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import { ForbiddenError, NotFoundError } from '../lib/errors.js';
import type { PersonRole } from '../lib/identity.js';
import { buildCursorPage, decodeCursor, type CursorPage } from '../lib/pagination.js';
import type { AuthenticatedUser } from '../middleware/auth.js';
import { recordAuditLog } from './audit.service.js';
import type { PostStatus } from './feed.service.js';
import { createNotification } from './notifications.service.js';

export type AchievementCategory =
  | 'contest'
  | 'research'
  | 'job'
  | 'hackathon'
  | 'scholarship';

export interface AchievementItem {
  id: string;
  title: string;
  people: string;
  category: AchievementCategory;
  achievedDate: string;
  description: string;
  imageUrl: string | null;
  status: PostStatus;
  featured: boolean;
  submittedByPersonId: string;
  createdAt: string;
  updatedAt: string;
}

interface AchievementRow {
  id: string;
  title: string;
  people: string;
  category: AchievementCategory;
  achieved_date: string;
  description: string;
  image_url: string | null;
  status: PostStatus;
  featured: boolean;
  submitted_by_person_id: string;
  created_at: Date | string;
  updated_at: Date | string;
}

const liveCursorSchema = z.object({
  featured: z.boolean(),
  achievedDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  id: z.string().uuid(),
});

const pendingCursorSchema = z.object({
  createdAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function isModeratorOrAdmin(roles: readonly PersonRole[]): boolean {
  return roles.includes('moderator') || roles.includes('admin');
}

function mapAchievementRow(row: AchievementRow): AchievementItem {
  return {
    id: row.id,
    title: row.title,
    people: row.people,
    category: row.category,
    achievedDate: row.achieved_date,
    description: row.description,
    imageUrl: row.image_url,
    status: row.status,
    featured: Boolean(row.featured),
    submittedByPersonId: row.submitted_by_person_id,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

const ACHIEVEMENT_COLUMNS = `
  id,
  title,
  people,
  category,
  TO_CHAR(achieved_date, 'YYYY-MM-DD') AS achieved_date,
  description,
  image_url,
  status,
  featured,
  submitted_by_person_id,
  created_at,
  updated_at
`;

export async function listLiveAchievements(
  db: pg.Pool,
  params: { category?: AchievementCategory; cursor?: string; limit: number },
): Promise<CursorPage<AchievementItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, liveCursorSchema) : null;
  const queryParams: unknown[] = [];
  const conditions: string[] = [`status = 'live'`];

  if (params.category) {
    const idx = queryParams.push(params.category);
    conditions.push(`category = $${idx}`);
  }

  if (decoded) {
    const featIdx = queryParams.push(decoded.featured);
    const dateIdx = queryParams.push(decoded.achievedDate);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(($${featIdx}::boolean = TRUE AND featured = FALSE) OR (featured = $${featIdx}::boolean AND (achieved_date < $${dateIdx}::date OR (achieved_date = $${dateIdx}::date AND id < $${idIdx}::uuid))))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<AchievementRow>(
    `SELECT ${ACHIEVEMENT_COLUMNS}
     FROM achievements
     WHERE ${conditions.join(' AND ')}
     ORDER BY featured DESC, achieved_date DESC, id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapAchievementRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    featured: last.featured,
    achievedDate: last.achievedDate,
    id: last.id,
  }));
}

export async function listPendingAchievements(
  db: pg.Pool,
  params: { cursor?: string; limit: number },
): Promise<CursorPage<AchievementItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, pendingCursorSchema) : null;
  const queryParams: unknown[] = [];
  const conditions: string[] = [`status = 'pending'`];

  if (decoded) {
    const createdIdx = queryParams.push(decoded.createdAt);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(created_at < $${createdIdx}::timestamptz OR (created_at = $${createdIdx}::timestamptz AND id < $${idIdx}::uuid))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<AchievementRow>(
    `SELECT ${ACHIEVEMENT_COLUMNS}
     FROM achievements
     WHERE ${conditions.join(' AND ')}
     ORDER BY created_at DESC, id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapAchievementRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    createdAt: last.createdAt,
    id: last.id,
  }));
}

export async function createAchievement(
  pool: pg.Pool,
  actor: AuthenticatedUser,
  input: {
    title: string;
    people: string;
    category: AchievementCategory;
    achievedDate: string;
    description?: string;
    imageUrl?: string | null;
  },
): Promise<AchievementItem> {
  const autoPublish =
    actor.kind === 'faculty' ||
    actor.isPrimaryAdmin ||
    actor.roles.includes('admin');
  const status: PostStatus = autoPublish ? 'live' : 'pending';
  const moderatedBy = autoPublish ? actor.personId : null;

  const res = await pool.query<AchievementRow>(
    `INSERT INTO achievements (
       title, people, category, achieved_date, description, image_url,
       status, featured, submitted_by_person_id, moderated_by_person_id
     )
     VALUES ($1, $2, $3, $4::date, $5, $6, $7, FALSE, $8, $9)
     RETURNING ${ACHIEVEMENT_COLUMNS}`,
    [
      input.title,
      input.people,
      input.category,
      input.achievedDate,
      input.description ?? '',
      input.imageUrl ?? null,
      status,
      actor.personId,
      moderatedBy,
    ],
  );

  return mapAchievementRow(res.rows[0]!);
}

export async function updateAchievement(
  pool: pg.Pool,
  actorPersonId: string,
  achievementId: string,
  input: {
    title?: string;
    people?: string;
    category?: AchievementCategory;
    achievedDate?: string;
    description?: string;
    imageUrl?: string | null;
    status?: PostStatus;
    featured?: boolean;
  },
): Promise<AchievementItem> {
  return withTransaction(async (client) => {
    const existingRes = await client.query<AchievementRow>(
      `SELECT ${ACHIEVEMENT_COLUMNS}
       FROM achievements
       WHERE id = $1
       FOR UPDATE`,
      [achievementId],
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('achievement_not_found', 'Achievement not found.');
    }

    const nextStatus = input.status ?? existing.status;
    const nextFeatured = input.featured === undefined ? existing.featured : input.featured;

    if (nextFeatured && nextStatus === 'live') {
      await client.query(
        `UPDATE achievements
         SET featured = FALSE
         WHERE featured = TRUE AND status = 'live' AND id <> $1`,
        [achievementId],
      );
    }

    const updatedRes = await client.query<AchievementRow>(
      `UPDATE achievements
       SET title = $2,
           people = $3,
           category = $4,
           achieved_date = $5::date,
           description = $6,
           image_url = $7,
           status = $8,
           featured = $9,
           moderated_by_person_id = $10
       WHERE id = $1
       RETURNING ${ACHIEVEMENT_COLUMNS}`,
      [
        achievementId,
        input.title ?? existing.title,
        input.people ?? existing.people,
        input.category ?? existing.category,
        input.achievedDate ?? existing.achieved_date,
        input.description ?? existing.description,
        input.imageUrl === undefined ? existing.image_url : input.imageUrl,
        nextStatus,
        nextFeatured,
        actorPersonId,
      ],
    );

    const updated = mapAchievementRow(updatedRes.rows[0]!);

    if (
      input.status !== undefined &&
      input.status !== existing.status &&
      existing.submitted_by_person_id !== actorPersonId
    ) {
      let title = 'Achievement submission updated';
      let body = `Your achievement "${updated.title}" is now ${nextStatus}.`;
      if (nextStatus === 'live') {
        title = 'Achievement approved';
        body = `Your achievement "${updated.title}" is now live on the Wall of Fame.`;
      } else if (nextStatus === 'rejected') {
        title = 'Achievement not approved';
        body = `Your achievement "${updated.title}" was rejected by a moderator.`;
      } else if (nextStatus === 'needs_edit') {
        title = 'Changes requested on achievement';
        body = `A moderator requested changes on "${updated.title}".`;
      }

      await createNotification(client, {
        recipientPersonId: existing.submitted_by_person_id,
        type: 'achievement_moderated',
        title,
        body,
        entityType: 'achievement',
        entityId: achievementId,
      });
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'achievement.update',
      targetType: 'achievement',
      targetId: achievementId,
      metadata: {
        previousStatus: existing.status,
        nextStatus,
        featured: nextFeatured,
      },
    });

    return updated;
  }, pool);
}

export async function deleteAchievement(
  pool: pg.Pool,
  actor: AuthenticatedUser,
  achievementId: string,
): Promise<void> {
  const existingRes = await pool.query<{
    id: string;
    status: PostStatus;
    submitted_by_person_id: string;
  }>(
    `SELECT id, status, submitted_by_person_id
     FROM achievements
     WHERE id = $1`,
    [achievementId],
  );
  const existing = existingRes.rows[0];
  if (!existing) {
    throw new NotFoundError('achievement_not_found', 'Achievement not found.');
  }

  const isMod = isModeratorOrAdmin(actor.roles);
  if (!isMod) {
    const isOwnEditable =
      existing.submitted_by_person_id === actor.personId &&
      (existing.status === 'pending' || existing.status === 'needs_edit');
    if (!isOwnEditable) {
      throw new ForbiddenError(
        'forbidden',
        'You can only delete your own pending or needs_edit achievements.',
      );
    }
  }

  await pool.query(`DELETE FROM achievements WHERE id = $1`, [achievementId]);
}
