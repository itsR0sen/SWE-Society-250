import type pg from 'pg';
import { z } from 'zod';
import { withTransaction } from '../db/pool.js';
import {
  ConflictError,
  ForbiddenError,
  NotFoundError,
  UnprocessableError,
} from '../lib/errors.js';
import type { PersonRole } from '../lib/identity.js';
import { buildCursorPage, decodeCursor, type CursorPage } from '../lib/pagination.js';
import type { AuthenticatedUser } from '../middleware/auth.js';
import { recordAuditLog, type DbQueryable } from './audit.service.js';
import { createNotification } from './notifications.service.js';

export type PostStatus = 'pending' | 'live' | 'rejected' | 'needs_edit';
export type ReactionType = 'like' | 'celebrate' | 'insightful';
export type PostFeedFilter = 'all' | 'society' | 'students';
export type ReportTargetType = 'post' | 'comment' | 'person';
export type ReportStatus = 'open' | 'resolved' | 'dismissed';

export interface PostItem {
  id: string;
  authorPersonId: string;
  authorName: string;
  authorPhotoUrl: string;
  asSociety: boolean;
  text: string;
  linkUrl: string | null;
  imageUrl: string | null;
  status: PostStatus;
  rejectReason: string | null;
  pinned: boolean;
  reactionCounts: {
    like: number;
    celebrate: number;
    insightful: number;
  };
  myReaction: ReactionType | null;
  commentCount: number;
  createdAt: string;
  updatedAt: string;
}

export interface CommentItem {
  id: string;
  postId: string;
  authorPersonId: string;
  authorName: string;
  authorPhotoUrl: string;
  parentId: string | null;
  text: string;
  createdAt: string;
}

export interface ReportItem {
  id: string;
  targetType: ReportTargetType;
  targetId: string;
  targetPreview: string;
  reason: string;
  status: ReportStatus;
  createdAt: string;
  updatedAt: string;
}

interface PostRow {
  id: string;
  author_person_id: string;
  author_name: string;
  author_photo_url: string;
  as_society: boolean;
  text: string;
  link_url: string | null;
  image_url: string | null;
  status: PostStatus;
  reject_reason: string | null;
  pinned: boolean;
  like_count: number;
  celebrate_count: number;
  insightful_count: number;
  my_reaction: ReactionType | null;
  comment_count: number;
  created_at: Date | string;
  updated_at: Date | string;
}

interface CommentRow {
  id: string;
  post_id: string;
  author_person_id: string;
  author_name: string;
  author_photo_url: string;
  parent_id: string | null;
  text: string;
  created_at: Date | string;
}

interface ReportRow {
  id: string;
  target_type: ReportTargetType;
  target_id: string;
  target_preview: string;
  reason: string;
  status: ReportStatus;
  created_at: Date | string;
  updated_at: Date | string;
}

const feedCursorSchema = z.object({
  pinned: z.boolean(),
  createdAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

const createdDescCursorSchema = z.object({
  createdAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

const commentCursorSchema = z.object({
  createdAt: z.string().datetime({ offset: true }),
  id: z.string().uuid(),
});

function toIso(val: Date | string): string {
  return val instanceof Date ? val.toISOString() : new Date(val).toISOString();
}

function isModeratorOrAdmin(roles: readonly PersonRole[]): boolean {
  return roles.includes('moderator') || roles.includes('admin');
}

function isCommitteeOrStaff(user: AuthenticatedUser): boolean {
  return (
    user.isCommitteeMember ||
    user.roles.includes('moderator') ||
    user.roles.includes('admin') ||
    user.roles.includes('advisor')
  );
}

function mapPostRow(row: PostRow): PostItem {
  return {
    id: row.id,
    authorPersonId: row.author_person_id,
    authorName: row.author_name,
    authorPhotoUrl: row.author_photo_url,
    asSociety: Boolean(row.as_society),
    text: row.text,
    linkUrl: row.link_url,
    imageUrl: row.image_url,
    status: row.status,
    rejectReason: row.reject_reason,
    pinned: Boolean(row.pinned),
    reactionCounts: {
      like: Number(row.like_count ?? 0),
      celebrate: Number(row.celebrate_count ?? 0),
      insightful: Number(row.insightful_count ?? 0),
    },
    myReaction: row.my_reaction ?? null,
    commentCount: Number(row.comment_count ?? 0),
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

function mapCommentRow(row: CommentRow): CommentItem {
  return {
    id: row.id,
    postId: row.post_id,
    authorPersonId: row.author_person_id,
    authorName: row.author_name,
    authorPhotoUrl: row.author_photo_url,
    parentId: row.parent_id,
    text: row.text,
    createdAt: toIso(row.created_at),
  };
}

function mapReportRow(row: ReportRow): ReportItem {
  return {
    id: row.id,
    targetType: row.target_type,
    targetId: row.target_id,
    targetPreview: row.target_preview,
    reason: row.reason,
    status: row.status,
    createdAt: toIso(row.created_at),
    updatedAt: toIso(row.updated_at),
  };
}

const POST_SELECT = `
  SELECT
    p.id,
    p.author_person_id,
    per.full_name AS author_name,
    per.photo_url AS author_photo_url,
    p.as_society,
    p.text,
    p.link_url,
    p.image_url,
    p.status,
    p.reject_reason,
    p.pinned,
    COALESCE(rc.like_count, 0)::int AS like_count,
    COALESCE(rc.celebrate_count, 0)::int AS celebrate_count,
    COALESCE(rc.insightful_count, 0)::int AS insightful_count,
    mr.type AS my_reaction,
    COALESCE(cc.comment_count, 0)::int AS comment_count,
    p.created_at,
    p.updated_at
  FROM posts p
  JOIN persons per ON per.id = p.author_person_id
  LEFT JOIN LATERAL (
    SELECT
      COUNT(*) FILTER (WHERE type = 'like') AS like_count,
      COUNT(*) FILTER (WHERE type = 'celebrate') AS celebrate_count,
      COUNT(*) FILTER (WHERE type = 'insightful') AS insightful_count
    FROM post_reactions pr
    WHERE pr.post_id = p.id
  ) rc ON TRUE
  LEFT JOIN post_reactions mr ON mr.post_id = p.id AND mr.person_id = $1
  LEFT JOIN LATERAL (
    SELECT COUNT(*) AS comment_count
    FROM comments c
    WHERE c.post_id = p.id
  ) cc ON TRUE
`;

async function fetchPostById(
  db: DbQueryable,
  viewerPersonId: string,
  postId: string,
): Promise<PostItem> {
  const res = await db.query<PostRow>(
    `${POST_SELECT} WHERE p.id = $2`,
    [viewerPersonId, postId],
  );
  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('post_not_found', 'Post not found.');
  }
  return mapPostRow(row);
}

export async function listLivePosts(
  db: pg.Pool,
  viewerPersonId: string,
  params: { filter: PostFeedFilter; cursor?: string; limit: number },
): Promise<CursorPage<PostItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, feedCursorSchema) : null;

  const queryParams: unknown[] = [viewerPersonId];
  const conditions: string[] = [`p.status = 'live'`];

  if (params.filter === 'society') {
    conditions.push(`p.as_society = TRUE`);
  } else if (params.filter === 'students') {
    conditions.push(`p.as_society = FALSE`);
  }

  if (decoded) {
    const pinnedIdx = queryParams.push(decoded.pinned);
    const createdIdx = queryParams.push(decoded.createdAt);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(($${pinnedIdx}::boolean = TRUE AND p.pinned = FALSE) OR (p.pinned = $${pinnedIdx}::boolean AND (p.created_at < $${createdIdx}::timestamptz OR (p.created_at = $${createdIdx}::timestamptz AND p.id < $${idIdx}::uuid))))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<PostRow>(
    `${POST_SELECT}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.pinned DESC, p.created_at DESC, p.id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapPostRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    pinned: last.pinned,
    createdAt: last.createdAt,
    id: last.id,
  }));
}

export async function listMyPosts(
  db: pg.Pool,
  viewerPersonId: string,
  params: { cursor?: string; limit: number },
): Promise<CursorPage<PostItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, createdDescCursorSchema) : null;
  const queryParams: unknown[] = [viewerPersonId];
  const conditions: string[] = [`p.author_person_id = $1`];

  if (decoded) {
    const createdIdx = queryParams.push(decoded.createdAt);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(p.created_at < $${createdIdx}::timestamptz OR (p.created_at = $${createdIdx}::timestamptz AND p.id < $${idIdx}::uuid))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<PostRow>(
    `${POST_SELECT}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.created_at DESC, p.id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapPostRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    createdAt: last.createdAt,
    id: last.id,
  }));
}

export async function listPendingPosts(
  db: pg.Pool,
  viewerPersonId: string,
  params: { cursor?: string; limit: number },
): Promise<CursorPage<PostItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, createdDescCursorSchema) : null;
  const queryParams: unknown[] = [viewerPersonId];
  const conditions: string[] = [`p.status = 'pending'`];

  if (decoded) {
    const createdIdx = queryParams.push(decoded.createdAt);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(p.created_at < $${createdIdx}::timestamptz OR (p.created_at = $${createdIdx}::timestamptz AND p.id < $${idIdx}::uuid))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<PostRow>(
    `${POST_SELECT}
     WHERE ${conditions.join(' AND ')}
     ORDER BY p.created_at DESC, p.id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapPostRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    createdAt: last.createdAt,
    id: last.id,
  }));
}

export async function getPost(
  db: pg.Pool,
  viewer: AuthenticatedUser,
  postId: string,
): Promise<PostItem> {
  const post = await fetchPostById(db, viewer.personId, postId);
  if (
    post.status !== 'live' &&
    post.authorPersonId !== viewer.personId &&
    !isModeratorOrAdmin(viewer.roles)
  ) {
    throw new ForbiddenError('forbidden', 'You do not have permission to view this post.');
  }
  return post;
}

export async function createPost(
  pool: pg.Pool,
  author: AuthenticatedUser,
  input: {
    text: string;
    asSociety?: boolean;
    linkUrl?: string | null;
    imageUrl?: string | null;
  },
): Promise<PostItem> {
  const asSociety = Boolean(input.asSociety);
  if (asSociety && !isCommitteeOrStaff(author)) {
    throw new ForbiddenError(
      'committee_required',
      'Only active committee members or staff can post as SUST SWE Society.',
    );
  }

  const status: PostStatus =
    asSociety || author.kind === 'faculty' ? 'live' : 'pending';

  return withTransaction(async (client) => {
    const insertRes = await client.query<{ id: string }>(
      `INSERT INTO posts (author_person_id, as_society, text, link_url, image_url, status)
       VALUES ($1, $2, $3, $4, $5, $6)
       RETURNING id`,
      [
        author.personId,
        asSociety,
        input.text,
        input.linkUrl ?? null,
        input.imageUrl ?? null,
        status,
      ],
    );
    return fetchPostById(client, author.personId, insertRes.rows[0]!.id);
  }, pool);
}

export async function updatePost(
  pool: pg.Pool,
  actor: AuthenticatedUser,
  postId: string,
  input: {
    text?: string;
    asSociety?: boolean;
    linkUrl?: string | null;
    imageUrl?: string | null;
    status?: PostStatus;
    rejectReason?: string | null;
    pinned?: boolean;
  },
): Promise<PostItem> {
  const isMod = isModeratorOrAdmin(actor.roles);

  if (!isMod) {
    if (
      input.status !== undefined ||
      input.pinned !== undefined ||
      input.rejectReason !== undefined
    ) {
      throw new ForbiddenError(
        'forbidden',
        'Only moderators or admins can modify post status, pinned, or rejectReason.',
      );
    }
  }

  return withTransaction(async (client) => {
    const existingRes = await client.query<{
      id: string;
      author_person_id: string;
      as_society: boolean;
      text: string;
      link_url: string | null;
      image_url: string | null;
      status: PostStatus;
      reject_reason: string | null;
      pinned: boolean;
      moderated_by_person_id: string | null;
    }>(
      `SELECT id, author_person_id, as_society, text, link_url, image_url, status,
              reject_reason, pinned, moderated_by_person_id
       FROM posts
       WHERE id = $1
       FOR UPDATE`,
      [postId],
    );

    const existing = existingRes.rows[0];
    if (!existing) {
      throw new NotFoundError('post_not_found', 'Post not found.');
    }

    if (!isMod) {
      if (existing.author_person_id !== actor.personId) {
        throw new ForbiddenError('forbidden', 'You can only edit your own posts.');
      }
      if (existing.status !== 'pending' && existing.status !== 'needs_edit') {
        throw new ForbiddenError(
          'post_not_editable',
          'Only pending or needs_edit posts can be edited by the author.',
        );
      }
      if (input.asSociety !== undefined && !actor.isCommitteeMember) {
        throw new ForbiddenError(
          'committee_required',
          'Only active committee members can change asSociety.',
        );
      }

      const nextText = input.text ?? existing.text;
      const nextLinkUrl = input.linkUrl === undefined ? existing.link_url : input.linkUrl;
      const nextImageUrl = input.imageUrl === undefined ? existing.image_url : input.imageUrl;
      const nextAsSociety = input.asSociety === undefined ? existing.as_society : input.asSociety;

      await client.query(
        `UPDATE posts
         SET text = $2,
             link_url = $3,
             image_url = $4,
             as_society = $5,
             status = 'pending',
             reject_reason = NULL,
             moderated_by_person_id = NULL
         WHERE id = $1`,
        [postId, nextText, nextLinkUrl, nextImageUrl, nextAsSociety],
      );

      return fetchPostById(client, actor.personId, postId);
    }

    // Moderator / Admin path
    const nextText = input.text ?? existing.text;
    const nextLinkUrl = input.linkUrl === undefined ? existing.link_url : input.linkUrl;
    const nextImageUrl = input.imageUrl === undefined ? existing.image_url : input.imageUrl;
    const nextAsSociety = input.asSociety === undefined ? existing.as_society : input.asSociety;
    const nextStatus = input.status ?? existing.status;
    const nextPinned = input.pinned === undefined ? existing.pinned : input.pinned;
    let nextRejectReason =
      input.rejectReason === undefined ? existing.reject_reason : input.rejectReason;
    if (nextStatus === 'live' && input.rejectReason === undefined) {
      nextRejectReason = null;
    }

    await client.query(
      `UPDATE posts
       SET text = $2,
           link_url = $3,
           image_url = $4,
           as_society = $5,
           status = $6,
           reject_reason = $7,
           pinned = $8,
           moderated_by_person_id = $9
       WHERE id = $1`,
      [
        postId,
        nextText,
        nextLinkUrl,
        nextImageUrl,
        nextAsSociety,
        nextStatus,
        nextRejectReason,
        nextPinned,
        actor.personId,
      ],
    );

    if (
      (input.status !== undefined && input.status !== existing.status) ||
      (input.rejectReason !== undefined && input.rejectReason !== existing.reject_reason)
    ) {
      if (existing.author_person_id !== actor.personId) {
        let title = 'Your post status was updated';
        let body = `Your post status is now ${nextStatus}.`;
        if (nextStatus === 'live') {
          title = 'Your post is now live';
          body = 'A moderator approved your post for the community feed.';
        } else if (nextStatus === 'rejected') {
          title = 'Your post was not approved';
          body = nextRejectReason
            ? `Reason: ${nextRejectReason}`
            : 'Your post was rejected by a moderator.';
        } else if (nextStatus === 'needs_edit') {
          title = 'Changes requested on your post';
          body = nextRejectReason
            ? `Requested changes: ${nextRejectReason}`
            : 'Please update your post and resubmit for review.';
        }

        await createNotification(client, {
          recipientPersonId: existing.author_person_id,
          type: 'post_moderated',
          title,
          body,
          entityType: 'post',
          entityId: postId,
        });
      }
    }

    await recordAuditLog(client, {
      actorPersonId: actor.personId,
      action: 'post.moderate',
      targetType: 'post',
      targetId: postId,
      metadata: {
        previousStatus: existing.status,
        nextStatus,
        pinned: nextPinned,
      },
    });

    return fetchPostById(client, actor.personId, postId);
  }, pool);
}

export async function deletePost(
  pool: pg.Pool,
  actor: AuthenticatedUser,
  postId: string,
): Promise<void> {
  const existingRes = await pool.query<{ author_person_id: string }>(
    `SELECT author_person_id FROM posts WHERE id = $1`,
    [postId],
  );
  const existing = existingRes.rows[0];
  if (!existing) {
    throw new NotFoundError('post_not_found', 'Post not found.');
  }

  const isMod = isModeratorOrAdmin(actor.roles);
  if (existing.author_person_id !== actor.personId && !isMod) {
    throw new ForbiddenError('forbidden', 'Only the post author or a moderator/admin can delete this post.');
  }

  await pool.query(`DELETE FROM posts WHERE id = $1`, [postId]);
}

export async function setPostReaction(
  pool: pg.Pool,
  actorPersonId: string,
  postId: string,
  type: ReactionType | null,
): Promise<PostItem> {
  return withTransaction(async (client) => {
    const postRes = await client.query<{ id: string; status: PostStatus }>(
      `SELECT id, status FROM posts WHERE id = $1`,
      [postId],
    );
    const post = postRes.rows[0];
    if (!post) {
      throw new NotFoundError('post_not_found', 'Post not found.');
    }
    if (post.status !== 'live') {
      throw new ConflictError('post_not_live', 'Reactions can only be set on live posts.');
    }

    if (type === null) {
      await client.query(
        `DELETE FROM post_reactions WHERE post_id = $1 AND person_id = $2`,
        [postId, actorPersonId],
      );
    } else {
      await client.query(
        `INSERT INTO post_reactions (post_id, person_id, type)
         VALUES ($1, $2, $3)
         ON CONFLICT (post_id, person_id)
         DO UPDATE SET type = EXCLUDED.type`,
        [postId, actorPersonId, type],
      );
    }

    return fetchPostById(client, actorPersonId, postId);
  }, pool);
}

export async function listComments(
  db: pg.Pool,
  viewer: AuthenticatedUser,
  postId: string,
  params: { cursor?: string; limit: number },
): Promise<CursorPage<CommentItem>> {
  const postRes = await db.query<{ id: string; status: PostStatus; author_person_id: string }>(
    `SELECT id, status, author_person_id FROM posts WHERE id = $1`,
    [postId],
  );
  const post = postRes.rows[0];
  if (!post) {
    throw new NotFoundError('post_not_found', 'Post not found.');
  }
  if (
    post.status !== 'live' &&
    post.author_person_id !== viewer.personId &&
    !isModeratorOrAdmin(viewer.roles)
  ) {
    throw new ForbiddenError('forbidden', 'You cannot view comments on this post.');
  }

  const decoded = params.cursor ? decodeCursor(params.cursor, commentCursorSchema) : null;
  const queryParams: unknown[] = [postId];
  let cursorClause = '';
  if (decoded) {
    queryParams.push(decoded.createdAt, decoded.id);
    cursorClause = `AND (c.created_at > $2::timestamptz OR (c.created_at = $2::timestamptz AND c.id > $3::uuid))`;
  }
  const limitIdx = queryParams.push(params.limit + 1);

  const res = await db.query<CommentRow>(
    `SELECT
       c.id,
       c.post_id,
       c.author_person_id,
       per.full_name AS author_name,
       per.photo_url AS author_photo_url,
       c.parent_id,
       c.text,
       c.created_at
     FROM comments c
     JOIN persons per ON per.id = c.author_person_id
     WHERE c.post_id = $1
     ${cursorClause}
     ORDER BY c.created_at ASC, c.id ASC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapCommentRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    createdAt: last.createdAt,
    id: last.id,
  }));
}

export async function createComment(
  pool: pg.Pool,
  authorPersonId: string,
  postId: string,
  input: { text: string; parentId?: string | null },
): Promise<CommentItem> {
  return withTransaction(async (client) => {
    const postRes = await client.query<{ id: string; status: PostStatus; author_person_id: string }>(
      `SELECT id, status, author_person_id FROM posts WHERE id = $1`,
      [postId],
    );
    const post = postRes.rows[0];
    if (!post) {
      throw new NotFoundError('post_not_found', 'Post not found.');
    }
    if (post.status !== 'live') {
      throw new ConflictError('post_not_live', 'Comments can only be added to live posts.');
    }

    const parentId = input.parentId ?? null;
    if (parentId !== null) {
      const parentRes = await client.query<{
        id: string;
        post_id: string;
        parent_id: string | null;
      }>(
        `SELECT id, post_id, parent_id FROM comments WHERE id = $1`,
        [parentId],
      );
      const parent = parentRes.rows[0];
      if (!parent) {
        throw new NotFoundError('comment_not_found', 'Parent comment not found.');
      }
      if (parent.post_id !== postId) {
        throw new UnprocessableError(
          'invalid_parent_comment',
          'Parent comment does not belong to this post.',
        );
      }
      if (parent.parent_id !== null) {
        throw new UnprocessableError(
          'comment_nesting_limit',
          'Replies can only be nested one level deep.',
        );
      }
    }

    const insertRes = await client.query<{ id: string }>(
      `INSERT INTO comments (post_id, author_person_id, parent_id, text)
       VALUES ($1, $2, $3, $4)
       RETURNING id`,
      [postId, authorPersonId, parentId, input.text],
    );
    const commentId = insertRes.rows[0]!.id;

    const rowRes = await client.query<CommentRow>(
      `SELECT
         c.id,
         c.post_id,
         c.author_person_id,
         per.full_name AS author_name,
         per.photo_url AS author_photo_url,
         c.parent_id,
         c.text,
         c.created_at
       FROM comments c
       JOIN persons per ON per.id = c.author_person_id
       WHERE c.id = $1`,
      [commentId],
    );

    const mapped = mapCommentRow(rowRes.rows[0]!);

    if (post.author_person_id !== authorPersonId) {
      await createNotification(client, {
        recipientPersonId: post.author_person_id,
        type: 'post_comment',
        title: 'New comment on your post',
        body: `${mapped.authorName} commented on your post.`,
        entityType: 'post',
        entityId: postId,
      });
    }

    return mapped;
  }, pool);
}

export async function deleteComment(
  pool: pg.Pool,
  actor: AuthenticatedUser,
  postId: string,
  commentId: string,
): Promise<void> {
  const existingRes = await pool.query<{ id: string; post_id: string; author_person_id: string }>(
    `SELECT id, post_id, author_person_id FROM comments WHERE id = $1`,
    [commentId],
  );
  const existing = existingRes.rows[0];
  if (!existing || existing.post_id !== postId) {
    throw new NotFoundError('comment_not_found', 'Comment not found.');
  }

  const isMod = isModeratorOrAdmin(actor.roles);
  if (existing.author_person_id !== actor.personId && !isMod) {
    throw new ForbiddenError(
      'forbidden',
      'Only the comment author or a moderator/admin can delete this comment.',
    );
  }

  await pool.query(`DELETE FROM comments WHERE id = $1`, [commentId]);
}

export async function createReport(
  pool: pg.Pool,
  reporterPersonId: string,
  input: {
    targetType: ReportTargetType;
    targetId: string;
    reason: string;
  },
): Promise<ReportItem> {
  let targetPreview = '';

  if (input.targetType === 'post') {
    const res = await pool.query<{ preview: string }>(
      `SELECT LEFT(text, 120) AS preview FROM posts WHERE id = $1`,
      [input.targetId],
    );
    if (!res.rows[0]) {
      throw new NotFoundError('target_not_found', 'Reported post not found.');
    }
    targetPreview = res.rows[0].preview;
  } else if (input.targetType === 'comment') {
    const res = await pool.query<{ preview: string }>(
      `SELECT LEFT(text, 120) AS preview FROM comments WHERE id = $1`,
      [input.targetId],
    );
    if (!res.rows[0]) {
      throw new NotFoundError('target_not_found', 'Reported comment not found.');
    }
    targetPreview = res.rows[0].preview;
  } else {
    const res = await pool.query<{ preview: string }>(
      `SELECT LEFT(full_name, 120) AS preview FROM persons WHERE id = $1`,
      [input.targetId],
    );
    if (!res.rows[0]) {
      throw new NotFoundError('target_not_found', 'Reported person not found.');
    }
    targetPreview = res.rows[0].preview;
  }

  try {
    const inserted = await pool.query<ReportRow>(
      `INSERT INTO reports (target_type, target_id, target_preview, reason, reported_by_person_id)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING id, target_type, target_id, target_preview, reason, status, created_at, updated_at`,
      [input.targetType, input.targetId, targetPreview, input.reason, reporterPersonId],
    );
    return mapReportRow(inserted.rows[0]!);
  } catch (err) {
    if (
      typeof err === 'object' &&
      err !== null &&
      'code' in err &&
      (err as { code?: string }).code === '23505'
    ) {
      throw new ConflictError(
        'duplicate_report',
        'You already have an open report for this target.',
      );
    }
    throw err;
  }
}

export async function listReports(
  db: pg.Pool,
  params: { status?: ReportStatus; cursor?: string; limit: number },
): Promise<CursorPage<ReportItem>> {
  const decoded = params.cursor ? decodeCursor(params.cursor, createdDescCursorSchema) : null;
  const queryParams: unknown[] = [];
  const conditions: string[] = [];

  if (params.status) {
    const idx = queryParams.push(params.status);
    conditions.push(`status = $${idx}`);
  }

  if (decoded) {
    const createdIdx = queryParams.push(decoded.createdAt);
    const idIdx = queryParams.push(decoded.id);
    conditions.push(
      `(created_at < $${createdIdx}::timestamptz OR (created_at = $${createdIdx}::timestamptz AND id < $${idIdx}::uuid))`,
    );
  }

  const limitIdx = queryParams.push(params.limit + 1);
  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const res = await db.query<ReportRow>(
    `SELECT id, target_type, target_id, target_preview, reason, status, created_at, updated_at
     FROM reports
     ${whereClause}
     ORDER BY created_at DESC, id DESC
     LIMIT $${limitIdx}`,
    queryParams,
  );

  const mapped = res.rows.map(mapReportRow);
  return buildCursorPage(mapped, params.limit, (last) => ({
    createdAt: last.createdAt,
    id: last.id,
  }));
}

export async function updateReport(
  pool: pg.Pool,
  actorPersonId: string,
  reportId: string,
  status: 'resolved' | 'dismissed',
): Promise<ReportItem> {
  return withTransaction(async (client) => {
    const res = await client.query<ReportRow>(
      `UPDATE reports
       SET status = $2,
           resolved_by_person_id = $3
       WHERE id = $1
       RETURNING id, target_type, target_id, target_preview, reason, status, created_at, updated_at`,
      [reportId, status, actorPersonId],
    );
    const row = res.rows[0];
    if (!row) {
      throw new NotFoundError('report_not_found', 'Report not found.');
    }

    await recordAuditLog(client, {
      actorPersonId,
      action: 'report.update',
      targetType: 'report',
      targetId: reportId,
      metadata: { status },
    });

    return mapReportRow(row);
  }, pool);
}
