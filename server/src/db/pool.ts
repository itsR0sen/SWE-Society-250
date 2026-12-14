import pg from 'pg';
import { env } from '../config/env.js';

const { Pool } = pg;

export function createPool(connectionString: string): pg.Pool {
  const newPool = new Pool({
    connectionString,
    max: 20,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
  });

  newPool.on('error', (err) => {
    // Emit structured stderr error without leaking query payloads
    console.error('[db] unexpected idle client error:', err.message);
  });

  return newPool;
}

export const pool: pg.Pool = createPool(env.DATABASE_URL);

export async function query<T extends pg.QueryResultRow = pg.QueryResultRow>(
  text: string,
  params?: readonly unknown[],
): Promise<pg.QueryResult<T>> {
  if (params && params.length > 0) {
    return pool.query<T>(text, [...params]);
  }
  return pool.query<T>(text);
}

export async function withTransaction<T>(
  fn: (client: pg.PoolClient) => Promise<T>,
  targetPool: pg.Pool = pool,
): Promise<T> {
  const client = await targetPool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    try {
      await client.query('ROLLBACK');
    } catch {
      // Ignore rollback failure when connection already dropped
    }
    throw err;
  } finally {
    client.release();
  }
}

export async function checkDbReady(targetPool: pg.Pool = pool): Promise<void> {
  await targetPool.query('SELECT 1');
}

export async function verifyLeastPrivilege(targetPool: pg.Pool = pool): Promise<boolean> {
  const result = await targetPool.query<{ rolsuper: boolean; rolcreaterole: boolean; rolcreatedb: boolean }>(
    `SELECT rolsuper, rolcreaterole, rolcreatedb
     FROM pg_roles
     WHERE rolname = current_user`,
  );
  const row = result.rows[0];
  if (!row) {
    return false;
  }
  return !row.rolsuper && !row.rolcreaterole && !row.rolcreatedb;
}

export async function closePool(targetPool: pg.Pool = pool): Promise<void> {
  await targetPool.end();
}
