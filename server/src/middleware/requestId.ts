import crypto from 'node:crypto';
import type { NextFunction, Request, Response } from 'express';
import pino, { type DestinationStream, type Logger } from 'pino';
import { pinoHttp, type HttpLogger } from 'pino-http';
import { env } from '../config/env.js';

declare global {
  namespace Express {
    interface Request {
      requestId?: string;
    }
  }
}

export function isConcernsRequest(req: { originalUrl?: string; url?: string } | undefined): boolean {
  const url = req?.originalUrl ?? req?.url ?? '';
  return /^(\/api\/v1)?\/concerns(\/|$|\?)/i.test(url);
}

export function sanitizeConcernsUrl(rawUrl: string | undefined): string | undefined {
  if (!rawUrl) return rawUrl;
  return rawUrl.replace(/(\/concerns\/track\/)[^?#]+/i, '$1[REDACTED]');
}

export function requestIdMiddleware(req: Request, res: Response, next: NextFunction): void {
  const incoming = req.header('x-request-id')?.trim();
  const reqId = incoming && incoming.length > 0 && incoming.length <= 128 ? incoming : crypto.randomUUID();
  req.requestId = reqId;
  res.setHeader('X-Request-Id', reqId);
  next();
}

export function createLogger(stream?: DestinationStream): Logger {
  const options: pino.LoggerOptions = {
    level: env.NODE_ENV === 'test' && !stream ? 'silent' : 'info',
    redact: {
      paths: [
        'req.headers.authorization',
        'req.headers["x-step-up"]',
        'req.headers.cookie',
        'req.body.password',
        'req.body.newPassword',
        'req.body.currentPassword',
        'req.body.otp',
        'req.body.refreshToken',
        'req.body.stepUpToken',
        'res.headers["set-cookie"]',
      ],
      remove: true,
    },
  };

  return stream ? pino(options, stream) : pino(options);
}

export function createHttpLogger(stream?: DestinationStream): HttpLogger<Request, Response> {
  const logger = createLogger(stream);

  return pinoHttp<Request, Response>({
    logger,
    genReqId(req) {
      return req.requestId ?? crypto.randomUUID();
    },
    customProps(req) {
      if (isConcernsRequest(req)) {
        return {};
      }
      return {
        requestId: req.requestId,
      };
    },
    serializers: {
      req(rawReq) {
        const req = rawReq as unknown as {
          id?: unknown;
          method?: string;
          url?: string;
          originalUrl?: string;
          query?: unknown;
          params?: unknown;
          headers?: Record<string, unknown>;
        };

        if (isConcernsRequest(req)) {
          return {
            id: req.id,
            method: req.method,
            url: sanitizeConcernsUrl(req.originalUrl ?? req.url),
          };
        }

        const safeHeaders: Record<string, unknown> = {};
        if (req.headers) {
          for (const [key, value] of Object.entries(req.headers)) {
            const lower = key.toLowerCase();
            if (lower === 'authorization' || lower === 'x-step-up' || lower === 'cookie') {
              continue;
            }
            safeHeaders[key] = value;
          }
        }

        return {
          id: req.id,
          method: req.method,
          url: req.originalUrl ?? req.url,
          query: req.query,
          params: req.params,
          headers: safeHeaders,
        };
      },
      res(rawRes) {
        const res = rawRes as unknown as {
          statusCode?: number;
          req?: { originalUrl?: string; url?: string };
        };
        if (isConcernsRequest(res.req)) {
          return {
            statusCode: res.statusCode,
          };
        }
        return {
          statusCode: res.statusCode,
        };
      },
    },
  });
}
