import { createApp } from './app.js';
import { env } from './config/env.js';
import { closePool, pool, verifyLeastPrivilege } from './db/pool.js';
import { createLogger } from './middleware/requestId.js';

const logger = createLogger();

async function startServer(): Promise<void> {
  const isLeastPrivilege = await verifyLeastPrivilege(pool).catch(() => false);
  if (!isLeastPrivilege) {
    logger.warn('Runtime database role has elevated privileges; expected least-privilege app_user.');
  }

  const app = createApp({ pool });
  const server = app.listen(env.PORT, '0.0.0.0', () => {
    logger.info({ port: env.PORT, env: env.NODE_ENV }, 'SUST SWE Society API listening');
  });
  server.keepAliveTimeout = 65_000;
  server.headersTimeout = 66_000;

  let shuttingDown = false;
  const shutdown = (signal: string) => {
    if (shuttingDown) return;
    shuttingDown = true;
    logger.info({ signal }, 'Shutting down gracefully');

    const forceTimer = setTimeout(() => {
      logger.error('Forced shutdown after timeout');
      process.exit(1);
    }, 10_000);
    forceTimer.unref();

    server.close(async (err) => {
      if (err) {
        logger.error({ err: err.message }, 'Error closing HTTP server');
      }
      try {
        await closePool(pool);
      } catch (poolErr) {
        logger.error(
          { err: poolErr instanceof Error ? poolErr.message : String(poolErr) },
          'Error closing DB pool',
        );
      }
      clearTimeout(forceTimer);
      process.exit(err ? 1 : 0);
    });
  };

  process.on('SIGINT', () => shutdown('SIGINT'));
  process.on('SIGTERM', () => shutdown('SIGTERM'));
}

startServer().catch((err: unknown) => {
  logger.error(
    { err: err instanceof Error ? err.message : String(err) },
    'Failed to start server',
  );
  process.exit(1);
});
