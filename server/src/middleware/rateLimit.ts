import type { NextFunction, Request, RequestHandler, Response } from 'express';
import rateLimit from 'express-rate-limit';

export interface RateLimiters {
  global: RequestHandler;
  authIdentify: RequestHandler;
  authLogin: RequestHandler;
  authOtp: RequestHandler;
  concernsSubmit: RequestHandler;
}

const noopLimiter: RequestHandler = (_req: Request, _res: Response, next: NextFunction) => {
  next();
};

function createJsonLimiter(windowMs: number, max: number, code: string, message: string): RequestHandler {
  return rateLimit({
    windowMs,
    max,
    standardHeaders: true,
    legacyHeaders: false,
    handler: (_req, res) => {
      res.status(429).json({ code, message });
    },
  });
}

export function createRateLimiters(enabled = true): RateLimiters {
  if (!enabled) {
    return {
      global: noopLimiter,
      authIdentify: noopLimiter,
      authLogin: noopLimiter,
      authOtp: noopLimiter,
      concernsSubmit: noopLimiter,
    };
  }

  return {
    global: createJsonLimiter(
      60 * 1000,
      300,
      'rate_limit_exceeded',
      'Too many requests. Please slow down.',
    ),
    authIdentify: createJsonLimiter(
      15 * 60 * 1000,
      100,
      'rate_limit_exceeded',
      'Too many identification requests. Please try again later.',
    ),
    authLogin: createJsonLimiter(
      15 * 60 * 1000,
      60,
      'rate_limit_exceeded',
      'Too many login attempts from this IP. Please try again later.',
    ),
    authOtp: createJsonLimiter(
      15 * 60 * 1000,
      60,
      'rate_limit_exceeded',
      'Too many OTP requests from this IP. Please try again later.',
    ),
    concernsSubmit: createJsonLimiter(
      15 * 60 * 1000,
      30,
      'rate_limit_exceeded',
      'Too many concern submissions from this IP. Please try again later.',
    ),
  };
}
