import compression from 'compression';
import cors from 'cors';
import express, { type Express, type Request, type Response } from 'express';
import helmet from 'helmet';
import type pg from 'pg';
import type { DestinationStream } from 'pino';
import { env } from './config/env.js';
import { pool as defaultPool } from './db/pool.js';
import { errorHandler } from './lib/errors.js';
import { createMailer, type Mailer } from './lib/mailer.js';
import { createRateLimiters, type RateLimiters } from './middleware/rateLimit.js';
import { createHttpLogger, requestIdMiddleware } from './middleware/requestId.js';
import achievementsRouter from './routes/achievements.js';
import { createAuthRouter } from './routes/auth.js';
import calendarRouter from './routes/calendar.js';
import committeeRouter from './routes/committee.js';
import concernsRouter from './routes/concerns.js';
import connectionsRouter from './routes/connections.js';
import eventsRouter from './routes/events.js';
import feedRouter from './routes/feed.js';
import membershipsRouter from './routes/memberships.js';
import notificationsRouter from './routes/notifications.js';
import personsRouter from './routes/persons.js';
import platformRouter from './routes/platform.js';

export interface CreateAppOptions {
  pool?: pg.Pool;
  mailer?: Mailer;
  logStream?: DestinationStream;
  enableRateLimit?: boolean;
}

export function createApp(options: CreateAppOptions = {}): Express {
  const app = express();
  const dbPool = options.pool ?? defaultPool;
  const mailer = options.mailer ?? createMailer();
  const limiters: RateLimiters = createRateLimiters(
    options.enableRateLimit ?? env.NODE_ENV !== 'test',
  );

  app.locals.pool = dbPool;
  app.locals.mailer = mailer;
  app.locals.limiters = limiters;

  app.disable('x-powered-by');
  app.set('trust proxy', 1);

  app.use(requestIdMiddleware);
  app.use(createHttpLogger(options.logStream));
  app.use(helmet());
  app.use(
    cors({
      origin: env.corsOriginsList,
      credentials: false,
      methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
      allowedHeaders: ['Content-Type', 'Authorization', 'X-Step-Up', 'X-Request-Id'],
      exposedHeaders: ['X-Request-Id'],
    }),
  );
  app.use(compression());
  app.use(express.json({ limit: '100kb' }));
  app.use(express.text({ type: 'text/csv', limit: '100kb' }));
  app.use(limiters.global);

  // API v1 routers
  app.use('/api/v1', platformRouter);
  app.use('/api/v1/auth', createAuthRouter(limiters));
  app.use('/api/v1', personsRouter);
  app.use('/api/v1/committee', committeeRouter);
  app.use('/api/v1/memberships', membershipsRouter);
  app.use('/api/v1', feedRouter);
  app.use('/api/v1/connections', connectionsRouter);
  app.use('/api/v1/notifications', notificationsRouter);
  app.use('/api/v1/events', eventsRouter);
  app.use('/api/v1/calendar', calendarRouter);
  app.use('/api/v1/achievements', achievementsRouter);
  app.use('/api/v1/concerns', concernsRouter);

  app.use((_req: Request, res: Response) => {
    res.status(404).json({
      code: 'not_found',
      message: 'The requested endpoint does not exist.',
    });
  });

  app.use(errorHandler);

  return app;
}
