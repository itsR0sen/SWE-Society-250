import { Router, type NextFunction, type Request, type Response } from 'express';
import type pg from 'pg';
import { z } from 'zod';
import { pool as defaultPool } from '../db/pool.js';
import type { Mailer } from '../lib/mailer.js';
import { nfcTrimmedString } from '../lib/validation.js';
import {
  authenticate,
  publicRoute,
  requireActive,
  requireVerified,
} from '../middleware/auth.js';
import type { RateLimiters } from '../middleware/rateLimit.js';
import {
  changePassword,
  completeOnboarding,
  forgotPassword,
  identify,
  login,
  logout,
  refreshSession,
  resendOtp,
  resetPassword,
  signup,
  stepUp,
  updateMe,
  verifyOtp,
} from '../services/auth.service.js';
import { loadSessionUser } from '../services/auth.service.js';

const identifySchema = z
  .object({
    email: nfcTrimmedString(3, 254),
  })
  .strict();

const signupSchema = z
  .object({
    email: nfcTrimmedString(3, 254),
    password: z.string().min(1).max(128),
    fullName: nfcTrimmedString(2, 120),
  })
  .strict();

const verifyOtpSchema = z
  .object({
    email: nfcTrimmedString(3, 254),
    otp: z
      .string()
      .trim()
      .regex(/^\d{6}$/, 'OTP must be a 6-digit code.'),
  })
  .strict();

const resendOtpSchema = z
  .object({
    email: nfcTrimmedString(3, 254),
    purpose: z.enum(['signup_verify', 'password_reset']),
  })
  .strict();

const loginSchema = z
  .object({
    email: nfcTrimmedString(3, 254),
    password: z.string().min(1).max(128),
  })
  .strict();

const refreshSchema = z
  .object({
    refreshToken: z.string().trim().min(16),
  })
  .strict();

const logoutSchema = z
  .object({
    refreshToken: z.string().trim().min(16),
  })
  .strict();

const forgotPasswordSchema = z
  .object({
    email: nfcTrimmedString(3, 254),
  })
  .strict();

const resetPasswordSchema = z
  .object({
    email: nfcTrimmedString(3, 254),
    otp: z
      .string()
      .trim()
      .regex(/^\d{6}$/, 'OTP must be a 6-digit code.'),
    newPassword: z.string().min(1).max(128),
  })
  .strict();

const stepUpSchema = z
  .object({
    password: z.string().min(1).max(128),
  })
  .strict();

const changePasswordSchema = z
  .object({
    currentPassword: z.string().min(1).max(128),
    newPassword: z.string().min(1).max(128),
  })
  .strict();

function getPool(req: Request): pg.Pool {
  return (req.app.locals.pool as pg.Pool | undefined) ?? defaultPool;
}

function getMailer(req: Request): Mailer {
  return req.app.locals.mailer as Mailer;
}

export function createAuthRouter(limiters: RateLimiters): Router {
  const router = Router();

  router.post(
    '/identify',
    publicRoute,
    limiters.authIdentify,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = identifySchema.parse(req.body);
        const result = await identify(getPool(req), getMailer(req), body.email);
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/signup',
    publicRoute,
    limiters.authOtp,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = signupSchema.parse(req.body);
        const result = await signup(getPool(req), getMailer(req), body);
        res.status(201).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/verify-otp',
    publicRoute,
    limiters.authOtp,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = verifyOtpSchema.parse(req.body);
        const result = await verifyOtp(getPool(req), body, req.header('user-agent') ?? '');
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/resend-otp',
    publicRoute,
    limiters.authOtp,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = resendOtpSchema.parse(req.body);
        const result = await resendOtp(getPool(req), getMailer(req), body);
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/login',
    publicRoute,
    limiters.authLogin,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = loginSchema.parse(req.body);
        const result = await login(getPool(req), body, req.header('user-agent') ?? '');
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/refresh',
    publicRoute,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = refreshSchema.parse(req.body);
        const result = await refreshSession(
          getPool(req),
          body.refreshToken,
          req.header('user-agent') ?? '',
        );
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/logout',
    authenticate,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = logoutSchema.parse(req.body);
        await logout(getPool(req), body.refreshToken);
        res.status(204).send();
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/forgot-password',
    publicRoute,
    limiters.authOtp,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = forgotPasswordSchema.parse(req.body);
        const result = await forgotPassword(getPool(req), getMailer(req), body.email);
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/reset-password',
    publicRoute,
    limiters.authOtp,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = resetPasswordSchema.parse(req.body);
        const result = await resetPassword(getPool(req), body);
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/step-up',
    authenticate,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = stepUpSchema.parse(req.body);
        const result = await stepUp(getPool(req), req.user!.userId, body.password);
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/change-password',
    authenticate,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const body = changePasswordSchema.parse(req.body);
        const result = await changePassword(getPool(req), req.user!.userId, body);
        res.status(200).json(result);
      } catch (err) {
        next(err);
      }
    },
  );

  router.get('/me', authenticate, async (req: Request, res: Response, next: NextFunction) => {
    try {
      const loaded = await loadSessionUser(getPool(req), req.user!.userId);
      res.status(200).json(loaded.user);
    } catch (err) {
      next(err);
    }
  });

  router.put(
    '/onboarding',
    authenticate,
    requireVerified,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const updated = await completeOnboarding(getPool(req), req.user!.userId, req.body);
        res.status(200).json(updated);
      } catch (err) {
        next(err);
      }
    },
  );

  router.patch(
    '/me',
    authenticate,
    requireActive,
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const updated = await updateMe(getPool(req), req.user!.userId, req.body);
        res.status(200).json(updated);
      } catch (err) {
        next(err);
      }
    },
  );

  return router;
}
