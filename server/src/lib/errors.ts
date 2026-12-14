import type { NextFunction, Request, Response } from 'express';
import { ZodError } from 'zod';

export class AppError extends Error {
  public readonly statusCode: number;
  public readonly code: string;
  public readonly details?: unknown;

  constructor(statusCode: number, code: string, message: string, details?: unknown) {
    super(message);
    this.name = new.target.name;
    this.statusCode = statusCode;
    this.code = code;
    this.details = details;
  }
}

export class BadRequestError extends AppError {
  constructor(code = 'bad_request', message = 'Invalid request', details?: unknown) {
    super(400, code, message, details);
  }
}

export class UnauthorizedError extends AppError {
  constructor(code = 'unauthorized', message = 'Authentication required', details?: unknown) {
    super(401, code, message, details);
  }
}

export class ForbiddenError extends AppError {
  constructor(code = 'forbidden', message = 'You do not have permission to perform this action', details?: unknown) {
    super(403, code, message, details);
  }
}

export class NotFoundError extends AppError {
  constructor(code = 'not_found', message = 'Resource not found', details?: unknown) {
    super(404, code, message, details);
  }
}

export class ConflictError extends AppError {
  constructor(code = 'conflict', message = 'Resource conflict', details?: unknown) {
    super(409, code, message, details);
  }
}

export class UnprocessableError extends AppError {
  constructor(code = 'unprocessable_entity', message = 'Unprocessable entity', details?: unknown) {
    super(422, code, message, details);
  }
}

export class TooManyRequestsError extends AppError {
  constructor(code = 'too_many_requests', message = 'Too many requests', details?: unknown) {
    super(429, code, message, details);
  }
}

export class ServiceUnavailableError extends AppError {
  constructor(code = 'service_unavailable', message = 'Service temporarily unavailable', details?: unknown) {
    super(503, code, message, details);
  }
}

interface PgErrorLike {
  code?: string;
  constraint?: string;
  detail?: string;
}

function isPgErrorLike(err: unknown): err is PgErrorLike {
  return (
    typeof err === 'object' &&
    err !== null &&
    'code' in err &&
    typeof (err as { code?: unknown }).code === 'string'
  );
}

export function mapDatabaseError(err: unknown): AppError | null {
  if (!isPgErrorLike(err)) {
    return null;
  }

  switch (err.code) {
    case '23505':
      return new ConflictError('conflict', 'A conflicting record already exists.');
    case '23503':
      return new ConflictError('reference_conflict', 'Referenced record does not exist or is still in use.');
    case '23514':
      return new UnprocessableError('constraint_violation', 'Provided data violates integrity constraints.');
    case '22P02':
      return new BadRequestError('invalid_identifier', 'Malformed identifier or input format.');
    default:
      return null;
  }
}

export function errorHandler(
  err: unknown,
  req: Request,
  res: Response,
  _next: NextFunction,
): void {
  if (res.headersSent) {
    return;
  }

  if (err instanceof AppError) {
    const payload: { code: string; message: string; details?: unknown } = {
      code: err.code,
      message: err.message,
    };
    if (err.details !== undefined) {
      payload.details = err.details;
    }
    res.status(err.statusCode).json(payload);
    return;
  }

  if (err instanceof ZodError) {
    res.status(400).json({
      code: 'validation_error',
      message: 'Request validation failed.',
      details: err.issues.map((issue) => ({
        path: issue.path.join('.'),
        code: issue.code,
        message: issue.message,
      })),
    });
    return;
  }

  if (
    typeof err === 'object' &&
    err !== null &&
    'type' in err &&
    (err as { type?: unknown }).type === 'entity.parse.failed'
  ) {
    res.status(400).json({
      code: 'invalid_json',
      message: 'Malformed JSON request body.',
    });
    return;
  }

  if (
    typeof err === 'object' &&
    err !== null &&
    'type' in err &&
    (err as { type?: unknown }).type === 'entity.too.large'
  ) {
    res.status(413).json({
      code: 'payload_too_large',
      message: 'Request payload exceeds the 100 KB limit.',
    });
    return;
  }

  const mappedPg = mapDatabaseError(err);
  if (mappedPg) {
    res.status(mappedPg.statusCode).json({
      code: mappedPg.code,
      message: mappedPg.message,
    });
    return;
  }

  // Log unexpected internal errors without leaking stack/SQL to client.
  // Never log req.user/ip/body for concerns routes.
  const isConcernRoute =
    req.originalUrl.startsWith('/api/v1/concerns') || req.path.startsWith('/concerns');
  if (!isConcernRoute && req.log) {
    req.log.error(
      { errName: err instanceof Error ? err.name : 'UnknownError' },
      'Unhandled internal error',
    );
  }

  res.status(500).json({
    code: 'internal_error',
    message: 'An unexpected internal error occurred.',
  });
}
