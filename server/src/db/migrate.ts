import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import { runner } from 'node-pg-migrate';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function loadDotEnv(): void {
  const candidates = [
    path.resolve(__dirname, '../../.env'),
    path.resolve(__dirname, '../../../.env'),
    path.resolve(process.cwd(), '.env'),
  ];
  const envPath = candidates.find((candidate) => fs.existsSync(candidate));
  if (envPath) {
    dotenv.config({ path: envPath });
  }
}

loadDotEnv();

export function resolveMigrationsDir(): string {
  const candidates = [
    path.resolve(__dirname, '../../migrations'),
    path.resolve(__dirname, '../../../migrations'),
    path.resolve(process.cwd(), 'migrations'),
  ];
  for (const candidate of candidates) {
    if (fs.existsSync(candidate) && fs.statSync(candidate).isDirectory()) {
      return candidate;
    }
  }
  throw new Error(`Unable to locate migrations directory. Probed: ${candidates.join(', ')}`);
}

export interface RunMigrationsOptions {
  databaseUrl?: string;
  migrationsDir?: string;
  verbose?: boolean;
}

export async function runMigrations(options: RunMigrationsOptions = {}): Promise<void> {
  const databaseUrl =
    options.databaseUrl ?? process.env.MIGRATION_DATABASE_URL ?? process.env.DATABASE_URL;

  if (!databaseUrl) {
    throw new Error('MIGRATION_DATABASE_URL or DATABASE_URL must be set to run migrations.');
  }

  const migrationsDir = options.migrationsDir ?? resolveMigrationsDir();

  await runner({
    databaseUrl,
    dir: migrationsDir,
    direction: 'up',
    migrationsTable: 'pgmigrations',
    checkOrder: true,
    verbose: options.verbose ?? false,
    log: options.verbose ? console.log : () => undefined,
  });
}

const isCli =
  process.argv[1] !== undefined &&
  path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (isCli) {
  runMigrations({ verbose: true })
    .then(() => {
      console.log('[migrate] All migrations applied cleanly.');
    })
    .catch((err: unknown) => {
      console.error('[migrate] Failed:', err instanceof Error ? err.message : err);
      process.exitCode = 1;
    });
}
