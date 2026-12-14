import crypto from 'node:crypto';

/**
 * Structured JSON request logger with correlation ID.
 * Explicitly omits user identity on anonymous complaint submissions.
 */
export function requestLogger(req, res, next) {
  const requestId = req.headers['x-request-id'] || crypto.randomUUID();
  req.requestId = String(requestId);
  res.setHeader('X-Request-Id', req.requestId);

  const start = process.hrtime.bigint();
  res.on('finish', () => {
    const durationMs = Number(process.hrtime.bigint() - start) / 1e6;
    const isAnonymousComplaint =
      req.method === 'POST' && req.originalUrl.startsWith('/api/complaints');

    const entry = {
      ts: new Date().toISOString(),
      level: res.statusCode >= 500 ? 'error' : res.statusCode >= 400 ? 'warn' : 'info',
      requestId: req.requestId,
      method: req.method,
      path: req.originalUrl.split('?')[0],
      status: res.statusCode,
      durationMs: Math.round(durationMs * 100) / 100,
      userId: isAnonymousComplaint ? 'redacted-anonymous' : (req.user?.uid || null),
    };
    console.log(JSON.stringify(entry));
  });

  next();
}
