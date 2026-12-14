import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import { parsePaginationQuery } from '../lib/pagination.js';
import { nfcTrimmedString, safeHttpsUrl, uuidSchema } from '../lib/validation.js';
import { authenticate, requireActive, requireMember, requireRole } from '../middleware/auth.js';
import {
  createComment,
  createPost,
  createReport,
  deleteComment,
  deletePost,
  getPost,
  listComments,
  listLivePosts,
  listMyPosts,
  listPendingPosts,
  listReports,
  setPostReaction,
  updatePost,
  updateReport,
} from '../services/feed.service.js';

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

const listPostsQuerySchema = z.object({
  filter: z.enum(['all', 'society', 'students']).default('all'),
});

const createPostSchema = z
  .object({
    text: nfcTrimmedString(1, 4000),
    asSociety: z.boolean().default(false),
    linkUrl: safeHttpsUrl.nullable().optional(),
    imageUrl: safeHttpsUrl.nullable().optional(),
  })
  .strict();

const updatePostSchema = z
  .object({
    text: nfcTrimmedString(1, 4000).optional(),
    asSociety: z.boolean().optional(),
    linkUrl: safeHttpsUrl.nullable().optional(),
    imageUrl: safeHttpsUrl.nullable().optional(),
    status: z.enum(['pending', 'live', 'rejected', 'needs_edit']).optional(),
    rejectReason: nfcTrimmedString(0, 500).nullable().optional(),
    pinned: z.boolean().optional(),
  })
  .strict();

const setReactionSchema = z
  .object({
    type: z.enum(['like', 'celebrate', 'insightful']).nullable(),
  })
  .strict();

const createCommentSchema = z
  .object({
    text: nfcTrimmedString(1, 1000),
    parentId: uuidSchema.nullable().optional(),
  })
  .strict();

const createReportSchema = z
  .object({
    targetType: z.enum(['post', 'comment', 'person']),
    targetId: uuidSchema,
    reason: nfcTrimmedString(3, 500),
  })
  .strict();

const listReportsQuerySchema = z.object({
  status: z.enum(['open', 'resolved', 'dismissed']).optional(),
});

const updateReportSchema = z
  .object({
    status: z.enum(['resolved', 'dismissed']),
  })
  .strict();

const router = Router();

router.get('/posts', authenticate, requireActive, async (req: Request, res: Response, next: NextFunction) => {
  try {
    const query = listPostsQuerySchema.parse({ filter: req.query.filter });
    const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
    const page = await listLivePosts(getPool(req), req.user!.personId, {
      filter: query.filter,
      ...pagination,
    });
    res.status(200).json(page);
  } catch (err) {
    next(err);
  }
});

router.get(
  '/posts/mine',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
      const page = await listMyPosts(getPool(req), req.user!.personId, pagination);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/posts/pending',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
      const page = await listPendingPosts(getPool(req), req.user!.personId, pagination);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/posts/:postId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      const item = await getPost(getPool(req), req.user!, postId);
      res.status(200).json(item);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/posts',
  authenticate,
  requireActive,
  requireMember,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const body = createPostSchema.parse(req.body);
      const created = await createPost(getPool(req), req.user!, body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/posts/:postId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      const body = updatePostSchema.parse(req.body);
      const updated = await updatePost(getPool(req), req.user!, postId, body);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/posts/:postId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      await deletePost(getPool(req), req.user!, postId);
      res.status(204).send();
    } catch (err) {
      next(err);
    }
  },
);

router.put(
  '/posts/:postId/reactions',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      const body = setReactionSchema.parse(req.body);
      const updated = await setPostReaction(getPool(req), req.user!.personId, postId, body.type);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/posts/:postId/comments',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
      const page = await listComments(getPool(req), req.user!, postId, pagination);
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/posts/:postId/comments',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      const body = createCommentSchema.parse(req.body);
      const created = await createComment(getPool(req), req.user!.personId, postId, body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/posts/:postId/comments/:commentId',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const postId = uuidSchema.parse(req.params.postId);
      const commentId = uuidSchema.parse(req.params.commentId);
      await deleteComment(getPool(req), req.user!, postId, commentId);
      res.status(204).send();
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/reports',
  authenticate,
  requireActive,
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const body = createReportSchema.parse(req.body);
      const created = await createReport(getPool(req), req.user!.personId, body);
      res.status(201).json(created);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/reports',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin', 'advisor'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const query = listReportsQuerySchema.parse({ status: req.query.status });
      const pagination = parsePaginationQuery(req.query as Record<string, unknown>);
      const page = await listReports(getPool(req), {
        status: query.status,
        ...pagination,
      });
      res.status(200).json(page);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/reports/:reportId',
  authenticate,
  requireActive,
  requireRole('moderator', 'admin', 'advisor'),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const reportId = uuidSchema.parse(req.params.reportId);
      const body = updateReportSchema.parse(req.body);
      const updated = await updateReport(getPool(req), req.user!.personId, reportId, body.status);
      res.status(200).json(updated);
    } catch (err) {
      next(err);
    }
  },
);

export default router;
