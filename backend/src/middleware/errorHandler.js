export class ApiError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function notFoundHandler(_req, res) {
  res.status(404).json({
    code: 'not-found',
    message: 'Endpoint not found.',
  });
}

export function errorHandler(err, req, res, _next) {
  if (err instanceof ApiError) {
    return res.status(err.status).json({
      code: err.code,
      message: err.message,
      requestId: req.requestId,
    });
  }

  // Translate common PostgreSQL error codes into clean client responses.
  if (err?.code === '22P02') {
    return res.status(400).json({
      code: 'invalid-input',
      message: 'Invalid identifier or input format.',
      requestId: req.requestId,
    });
  }
  if (err?.code === '23505') {
    return res.status(409).json({
      code: 'conflict',
      message: 'A record with this unique value already exists.',
      requestId: req.requestId,
    });
  }
  if (err?.code === '23503' || err?.code === '23514') {
    return res.status(400).json({
      code: 'constraint-violation',
      message: 'Input violates data integrity rules.',
      requestId: req.requestId,
    });
  }

  console.error(
    JSON.stringify({
      ts: new Date().toISOString(),
      level: 'error',
      requestId: req.requestId,
      message: err?.message || 'Unhandled server error',
      pgCode: err?.code || null,
    }),
  );

  return res.status(500).json({
    code: 'internal-error',
    message: 'Something went wrong on the server. Please try again.',
    requestId: req.requestId,
  });
}
