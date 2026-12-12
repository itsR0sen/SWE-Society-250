import express from 'express';
import { query } from '../db/pool.js';
import {
  requireApproved,
  requireAuth,
  requireRole,
} from '../middleware/auth.js';
import { ApiError } from '../middleware/errorHandler.js';

export const postsRouter = express.Router();

const COMMITTEE_ROLES = new Set(['committee', 'moderator', 'gs', 'advisor']);
const MODERATOR_ROLES = new Set(['moderator', 'gs', 'advisor']);
const VALID_STATUSES = new Set(['pending', 'live', 'rejected', 'needs_edit']);
const VALID_REACTIONS = new Set(['like', 'celebrate', 'insightful']);

const POST_SELECT = `
  SELECT
    p.id,
    p.author_id,
    p.as_society,
    p.text,
    p.link_url,
    p.image_url,
    p.status,
    p.reject_reason,
    p.pinned,
    p.created_at,
    u.name AS author_name,
    u.photo_url AS author_photo,
    u.session AS author_session,
    COALESCE((SELECT COUNT(*)::int FROM post_reactions r WHERE r.post_id = p.id AND r.type = 'like'), 0) AS like_count,
    COALESCE((SELECT COUNT(*)::int FROM post_reactions r WHERE r.post_id = p.id AND r.type = 'celebrate'), 0) AS celebrate_count,
    COALESCE((SELECT COUNT(*)::int FROM post_reactions r WHERE r.post_id = p.id AND r.type = 'insightful'), 0) AS insightful_count,
    COALESCE((SELECT COUNT(*)::int FROM comments c WHERE c.post_id = p.id), 0) AS comment_count,
    (SELECT r.type FROM post_reactions r WHERE r.post_id = p.id AND r.user_id = $1) AS my_reaction
  FROM posts p
  JOIN users u ON u.uid = p.author_id
`;

function mapPost(row) {
  return {
    id: row.id,
    authorId: row.author_id,
    authorName: row.as_society ? 'SUST SWE Society' : row.author_name,
    authorPhoto: row.as_society ? '' : (row.author_photo || ''),
    authorSession: row.as_society ? 'Official' : (row.author_session || ''),
    asSociety: Boolean(row.as_society),
    text: row.text,
    linkUrl: row.link_url || null,
    imageUrl: row.image_url || null,
    status: row.status,
    rejectReason: row.reject_reason || null,
    pinned: Boolean(row.pinned),
    reactionCounts: {
      like: Number(row.like_count || 0),
      celebrate: Number(row.celebrate_count || 0),
      insightful: Number(row.insightful_count || 0),
    },
    myReaction: row.my_reaction || null,
    commentCount: Number(row.comment_count || 0),
    createdAt: new Date(row.created_at).toISOString(),
  };
}

// GET /api/posts (live feed)
postsRouter.get('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const limit = Math.min(Math.max(Number(req.query.limit || 30), 1), 100);
    const { rows } = await query(
      `${POST_SELECT}
       WHERE p.status = 'live'
       ORDER BY p.pinned DESC, p.created_at DESC
       LIMIT $2`,
      [req.user.uid, limit],
    );
    res.json({ posts: rows.map(mapPost) });
  } catch (err) {
    next(err);
  }
});

// GET /api/posts/mine
postsRouter.get('/mine', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const { rows } = await query(
      `${POST_SELECT}
       WHERE p.author_id = $1
       ORDER BY p.created_at DESC`,
      [req.user.uid],
    );
    res.json({ posts: rows.map(mapPost) });
  } catch (err) {
    next(err);
  }
});

// GET /api/posts/pending (moderators+)
postsRouter.get(
  '/pending',
  requireAuth,
  requireRole('moderator', 'gs', 'advisor'),
  async (req, res, next) => {
    try {
      const { rows } = await query(
        `${POST_SELECT}
         WHERE p.status = 'pending'
         ORDER BY p.created_at ASC`,
        [req.user.uid],
      );
      res.json({ posts: rows.map(mapPost) });
    } catch (err) {
      next(err);
    }
  },
);

// GET /api/posts/:id
postsRouter.get('/:id', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const { rows } = await query(
      `${POST_SELECT} WHERE p.id = $2`,
      [req.user.uid, req.params.id],
    );
    if (rows.length === 0) {
      throw new ApiError(404, 'not-found', 'Post not found.');
    }
    const post = rows[0];
    const canView =
      post.status === 'live' ||
      post.author_id === req.user.uid ||
      MODERATOR_ROLES.has(req.user.role);
    if (!canView) {
      throw new ApiError(403, 'forbidden', 'You cannot view this post.');
    }
    res.json({ post: mapPost(post) });
  } catch (err) {
    next(err);
  }
});

// POST /api/posts
postsRouter.post('/', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const isCommittee = COMMITTEE_ROLES.has(req.user.role);
    if (!req.user.is_member && !isCommittee) {
      throw new ApiError(
        403,
        'membership-required',
        'Paid society membership is required to create posts.',
      );
    }

    const text = String(req.body?.text || '').trim();
    if (text.length === 0 || text.length > 5000) {
      throw new ApiError(
        400,
        'invalid-text',
        'Post text must be between 1 and 5000 characters.',
      );
    }

    const asSociety = Boolean(req.body?.asSociety) && isCommittee;
    const status = asSociety ? 'live' : 'pending';
    const linkUrl = cleanOptionalUrl(req.body?.linkUrl);
    const imageUrl = cleanOptionalUrl(req.body?.imageUrl);

    const inserted = await query(
      `INSERT INTO posts (author_id, as_society, text, link_url, image_url, status)
       VALUES ($1, $2, $3, $4, $5, $6)
       RETURNING id`,
      [req.user.uid, asSociety, text, linkUrl, imageUrl, status],
    );
    const { rows } = await query(
      `${POST_SELECT} WHERE p.id = $2`,
      [req.user.uid, inserted.rows[0].id],
    );
    res.status(201).json({ post: mapPost(rows[0]) });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/posts/:id (moderation or author resubmit)
postsRouter.patch('/:id', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const existingRes = await query('SELECT * FROM posts WHERE id = $1', [
      req.params.id,
    ]);
    if (existingRes.rows.length === 0) {
      throw new ApiError(404, 'not-found', 'Post not found.');
    }
    const existing = existingRes.rows[0];
    const isMod = MODERATOR_ROLES.has(req.user.role);
    const isAuthor = existing.author_id === req.user.uid;

    if (isMod) {
      const status =
        req.body?.status && VALID_STATUSES.has(req.body.status)
          ? req.body.status
          : existing.status;
      const rejectReason =
        req.body?.rejectReason !== undefined
          ? String(req.body.rejectReason || '').trim() || null
          : existing.reject_reason;
      const pinned =
        typeof req.body?.pinned === 'boolean' ? req.body.pinned : existing.pinned;

      await query(
        `UPDATE posts SET status = $1, reject_reason = $2, pinned = $3 WHERE id = $4`,
        [status, rejectReason, pinned, req.params.id],
      );
    } else if (
      isAuthor &&
      (existing.status === 'pending' || existing.status === 'needs_edit')
    ) {
      const text = String(req.body?.text ?? existing.text).trim();
      if (!text) {
        throw new ApiError(400, 'invalid-text', 'Post text cannot be empty.');
      }
      await query(
        `UPDATE posts SET text = $1, status = 'pending', reject_reason = NULL WHERE id = $2`,
        [text, req.params.id],
      );
    } else {
      throw new ApiError(403, 'forbidden', 'Cannot edit this post.');
    }

    const { rows } = await query(
      `${POST_SELECT} WHERE p.id = $2`,
      [req.user.uid, req.params.id],
    );
    res.json({ post: mapPost(rows[0]) });
  } catch (err) {
    next(err);
  }
});

// DELETE /api/posts/:id
postsRouter.delete('/:id', requireAuth, requireApproved, async (req, res, next) => {
  try {
    const existingRes = await query('SELECT author_id FROM posts WHERE id = $1', [
      req.params.id,
    ]);
    if (existingRes.rows.length === 0) {
      throw new ApiError(404, 'not-found', 'Post not found.');
    }
    const canDelete =
      existingRes.rows[0].author_id === req.user.uid ||
      MODERATOR_ROLES.has(req.user.role);
    if (!canDelete) {
      throw new ApiError(403, 'forbidden', 'Cannot delete this post.');
    }
    await query('DELETE FROM posts WHERE id = $1', [req.params.id]);
    res.json({ deleted: true });
  } catch (err) {
    next(err);
  }
});

// PUT /api/posts/:id/reactions (toggle reaction)
postsRouter.put(
  '/:id/reactions',
  requireAuth,
  requireApproved,
  async (req, res, next) => {
    try {
      const type = String(req.body?.type || '');
      if (!VALID_REACTIONS.has(type)) {
        throw new ApiError(400, 'invalid-reaction', 'Invalid reaction type.');
      }
      const existing = await query(
        'SELECT type FROM post_reactions WHERE post_id = $1 AND user_id = $2',
        [req.params.id, req.user.uid],
      );
      if (existing.rows.length > 0 && existing.rows[0].type === type) {
        await query(
          'DELETE FROM post_reactions WHERE post_id = $1 AND user_id = $2',
          [req.params.id, req.user.uid],
        );
      } else {
        await query(
          `INSERT INTO post_reactions (post_id, user_id, type)
           VALUES ($1, $2, $3)
           ON CONFLICT (post_id, user_id) DO UPDATE SET type = EXCLUDED.type`,
          [req.params.id, req.user.uid, type],
        );
      }
      const { rows } = await query(
        `${POST_SELECT} WHERE p.id = $2`,
        [req.user.uid, req.params.id],
      );
      if (rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Post not found.');
      }
      res.json({ post: mapPost(rows[0]) });
    } catch (err) {
      next(err);
    }
  },
);

// GET /api/posts/:id/comments
postsRouter.get(
  '/:id/comments',
  requireAuth,
  requireApproved,
  async (req, res, next) => {
    try {
      const { rows } = await query(
        `SELECT c.id, c.author_id, c.text, c.parent_id, c.created_at,
                u.name AS author_name, u.photo_url AS author_photo
         FROM comments c
         JOIN users u ON u.uid = c.author_id
         WHERE c.post_id = $1
         ORDER BY c.created_at ASC`,
        [req.params.id],
      );
      res.json({
        comments: rows.map((r) => ({
          id: r.id,
          authorId: r.author_id,
          authorName: r.author_name,
          authorPhoto: r.author_photo || '',
          text: r.text,
          parentId: r.parent_id || null,
          createdAt: new Date(r.created_at).toISOString(),
        })),
      });
    } catch (err) {
      next(err);
    }
  },
);

// POST /api/posts/:id/comments
postsRouter.post(
  '/:id/comments',
  requireAuth,
  requireApproved,
  async (req, res, next) => {
    try {
      const text = String(req.body?.text || '').trim();
      if (!text || text.length > 2000) {
        throw new ApiError(
          400,
          'invalid-comment',
          'Comment must be between 1 and 2000 characters.',
        );
      }
      const parentId = req.body?.parentId ? String(req.body.parentId) : null;
      const { rows } = await query(
        `INSERT INTO comments (post_id, author_id, parent_id, text)
         VALUES ($1, $2, $3, $4)
         RETURNING id, author_id, text, parent_id, created_at`,
        [req.params.id, req.user.uid, parentId, text],
      );
      const r = rows[0];
      res.status(201).json({
        comment: {
          id: r.id,
          authorId: r.author_id,
          authorName: req.user.name,
          authorPhoto: req.user.photo_url || '',
          text: r.text,
          parentId: r.parent_id || null,
          createdAt: new Date(r.created_at).toISOString(),
        },
      });
    } catch (err) {
      next(err);
    }
  },
);

// DELETE /api/posts/:id/comments/:commentId (cascades replies)
postsRouter.delete(
  '/:id/comments/:commentId',
  requireAuth,
  requireApproved,
  async (req, res, next) => {
    try {
      const existing = await query(
        'SELECT author_id FROM comments WHERE id = $1 AND post_id = $2',
        [req.params.commentId, req.params.id],
      );
      if (existing.rows.length === 0) {
        throw new ApiError(404, 'not-found', 'Comment not found.');
      }
      const canDelete =
        existing.rows[0].author_id === req.user.uid ||
        MODERATOR_ROLES.has(req.user.role);
      if (!canDelete) {
        throw new ApiError(403, 'forbidden', 'Cannot delete this comment.');
      }
      await query('DELETE FROM comments WHERE id = $1', [req.params.commentId]);
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  },
);

function cleanOptionalUrl(v) {
  if (!v) return null;
  const trimmed = String(v).trim();
  return trimmed.length > 0 ? trimmed : null;
}
