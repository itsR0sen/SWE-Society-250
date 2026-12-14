import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import { config } from './config.js';
import { pool, query } from './db/pool.js';
import { errorHandler, notFoundHandler } from './middleware/errorHandler.js';
import { requestLogger } from './middleware/logger.js';
import { achievementsRouter } from './routes/achievements.js';
import { adminRouter } from './routes/admin.js';
import { authRouter } from './routes/auth.js';
import { calendarRouter } from './routes/calendar.js';
import { committeeRouter } from './routes/committee.js';
import { complaintsRouter } from './routes/complaints.js';
import { connectionsRouter } from './routes/connections.js';
import { eventsRouter } from './routes/events.js';
import { postsRouter } from './routes/posts.js';
import { reportsRouter } from './routes/reports.js';
import { usersRouter } from './routes/users.js';

export function createApp() {
  const app = express();

  app.set('trust proxy', 1);
  app.use(helmet());
  app.use(
    cors({
      origin: (origin, cb) => {
        if (!origin || config.corsOrigins.length === 0) return cb(null, true);
        if (config.corsOrigins.includes(origin)) return cb(null, true);
        return cb(new Error('Origin not allowed by CORS'));
      },
      credentials: true,
    }),
  );
  app.use(express.json({ limit: '256kb' }));
  app.use(requestLogger);

  // Health & monitoring endpoint
  app.get('/api/health', async (_req, res) => {
    const started = process.hrtime.bigint();
    try {
      await query('SELECT 1');
      const dbLatencyMs =
        Math.round((Number(process.hrtime.bigint() - started) / 1e6) * 100) / 100;
      res.json({
        status: 'ok',
        database: 'postgresql',
        dbLatencyMs,
        uptimeSeconds: Math.floor(process.uptime()),
        pool: {
          total: pool.totalCount,
          idle: pool.idleCount,
          waiting: pool.waitingCount,
        },
        memoryMb: Math.round(process.memoryUsage().rss / (1024 * 1024)),
      });
    } catch {
      res.status(503).json({ status: 'error', database: 'unavailable' });
    }
  });

  app.use('/api/auth', authRouter);
  app.use('/api/users', usersRouter);
  app.use('/api/admin', adminRouter);
  app.use('/api/posts', postsRouter);
  app.use('/api/connections', connectionsRouter);
  app.use('/api/committee', committeeRouter);
  app.use('/api/events', eventsRouter);
  app.use('/api/calendar', calendarRouter);
  app.use('/api/achievements', achievementsRouter);
  app.use('/api/complaints', complaintsRouter);
  app.use('/api/reports', reportsRouter);

  app.use(notFoundHandler);
  app.use(errorHandler);

  return app;
}
