import './testEnv.js';
import { Writable } from 'node:stream';
import type { Express } from 'express';
import pg from 'pg';
import request from 'supertest';
import { seedWithClient } from '../../seed/index.js';
import { createApp } from '../../src/app.js';
import { runMigrations } from '../../src/db/migrate.js';
import { createPool } from '../../src/db/pool.js';
import type { OtpPurpose } from '../../src/lib/crypto.js';
import { clearGlobalCapturedOtps, createMailer, type Mailer } from '../../src/lib/mailer.js';
import type { SessionUser } from '../../src/services/auth.service.js';

export const TEST_MIGRATION_DATABASE_URL = process.env.MIGRATION_DATABASE_URL!;
export const TEST_DATABASE_URL = process.env.DATABASE_URL!;

export interface TestDbHandles {
  adminPool: pg.Pool;
  appPool: pg.Pool;
}

export interface TestAppContext {
  app: Express;
  mailer: Mailer;
  logLines: string[];
  getParsedLogs: () => Array<Record<string, unknown>>;
  clearLogs: () => void;
}

let migrationsApplied = false;

export async function setupTestDatabase(): Promise<TestDbHandles> {
  if (!migrationsApplied) {
    await runMigrations({ databaseUrl: TEST_MIGRATION_DATABASE_URL, verbose: false });
    migrationsApplied = true;
  }

  const adminPool = createPool(TEST_MIGRATION_DATABASE_URL);
  const appPool = createPool(TEST_DATABASE_URL);

  const client = await adminPool.connect();
  try {
    await client.query('BEGIN');
    await seedWithClient(client);
    await client.query('COMMIT');
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }

  return { adminPool, appPool };
}

export async function resetTestDatabase(adminPool: pg.Pool): Promise<void> {
  clearGlobalCapturedOtps();
  const client = await adminPool.connect();
  try {
    await client.query('BEGIN');
    await client.query(`
      TRUNCATE TABLE
        audit_log,
        concern_replies,
        concerns,
        achievements,
        calendar_entries,
        events,
        notifications,
        connections,
        reports,
        comments,
        post_reactions,
        posts,
        membership_payments,
        memberships,
        authority_transfers,
        committee_members,
        committee_terms,
        refresh_tokens,
        email_otps,
        person_roles,
        users,
        persons
      RESTART IDENTITY CASCADE
    `);
    await client.query(`ALTER SEQUENCE member_code_seq RESTART WITH 1`);
    await client.query(`
      UPDATE society_state
      SET primary_admin_person_id = NULL,
          active_committee_term_id = NULL,
          updated_at = NOW()
      WHERE id = 1
    `);
    await client.query(`
      UPDATE app_settings
      SET student_email_domain = 'student.sust.edu',
          student_dept_code = '831',
          min_session_year = 2016,
          roll_min = 1,
          roll_max = 999,
          faculty_email_domain = 'sust.edu',
          faculty_dept_codes = ARRAY['swe', 'iict', 'cse'],
          membership_fee_bdt = 1000,
          concern_overdue_days = 7,
          updated_by_person_id = NULL,
          updated_at = NOW()
      WHERE id = 1
    `);
    await seedWithClient(client);
    await client.query('COMMIT');
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

export async function teardownTestDatabase(handles: TestDbHandles): Promise<void> {
  await handles.appPool.end();
  await handles.adminPool.end();
}

export function createTestAppContext(
  appPool: pg.Pool,
  options: { enableRateLimit?: boolean } = {},
): TestAppContext {
  const mailer = createMailer({ captureOutbox: true, useJsonTransport: true });
  const logLines: string[] = [];

  const logStream = new Writable({
    write(chunk, _encoding, callback) {
      const text = chunk.toString('utf8');
      for (const line of text.split('\n')) {
        const trimmed = line.trim();
        if (trimmed.length > 0) {
          logLines.push(trimmed);
        }
      }
      callback();
    },
  });

  const app = createApp({
    pool: appPool,
    mailer,
    logStream,
    enableRateLimit: options.enableRateLimit ?? false,
  });

  return {
    app,
    mailer,
    logLines,
    getParsedLogs() {
      return logLines.map((line) => JSON.parse(line) as Record<string, unknown>);
    },
    clearLogs() {
      logLines.length = 0;
    },
  };
}

export function getCapturedOtp(mailer: Mailer, email: string, purpose?: OtpPurpose): string {
  const otp = mailer.getLatestOtpFor(email, purpose);
  if (!otp) {
    throw new Error(`No captured OTP found for ${email}${purpose ? ` (${purpose})` : ''}.`);
  }
  return otp;
}

export async function signupAndVerifyUser(
  app: Express,
  mailer: Mailer,
  params: {
    email: string;
    password: string;
    fullName: string;
    onboarding?: Record<string, unknown>;
  },
): Promise<{
  accessToken: string;
  refreshToken: string;
  user: SessionUser;
}> {
  const signupRes = await request(app).post('/api/v1/auth/signup').send({
    email: params.email,
    password: params.password,
    fullName: params.fullName,
  });
  if (signupRes.status !== 201) {
    throw new Error(`signup failed (${signupRes.status}): ${JSON.stringify(signupRes.body)}`);
  }

  const otp = getCapturedOtp(mailer, params.email, 'signup_verify');
  const verifyRes = await request(app).post('/api/v1/auth/verify-otp').send({
    email: params.email,
    otp,
  });
  if (verifyRes.status !== 200) {
    throw new Error(`verify-otp failed (${verifyRes.status}): ${JSON.stringify(verifyRes.body)}`);
  }

  let { accessToken, refreshToken, user } = verifyRes.body as {
    accessToken: string;
    refreshToken: string;
    user: SessionUser;
  };

  if (params.onboarding) {
    const onboardRes = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${accessToken}`)
      .send(params.onboarding);
    if (onboardRes.status !== 200) {
      throw new Error(
        `onboarding failed (${onboardRes.status}): ${JSON.stringify(onboardRes.body)}`,
      );
    }
    user = onboardRes.body as SessionUser;
  }

  return { accessToken, refreshToken, user };
}

export async function createAdminUser(
  app: Express,
  adminPool: pg.Pool,
  mailer: Mailer,
  params: {
    email: string;
    password: string;
    fullName: string;
    isPrimaryAdmin?: boolean;
    onboarding?: Record<string, unknown>;
  },
): Promise<{
  accessToken: string;
  refreshToken: string;
  user: SessionUser;
}> {
  const session = await signupAndVerifyUser(app, mailer, params);
  await adminPool.query(
    `INSERT INTO person_roles (person_id, role)
     VALUES ($1, 'admin')
     ON CONFLICT (person_id, role) DO NOTHING`,
    [session.user.personId],
  );
  if (params.isPrimaryAdmin) {
    await adminPool.query(
      `UPDATE society_state SET primary_admin_person_id = $1 WHERE id = 1`,
      [session.user.personId],
    );
  }
  const meRes = await request(app)
    .get('/api/v1/auth/me')
    .set('Authorization', `Bearer ${session.accessToken}`);
  if (meRes.status !== 200) {
    throw new Error(`GET /auth/me failed (${meRes.status})`);
  }
  return {
    ...session,
    user: meRes.body as SessionUser,
  };
}

export async function getStepUpToken(
  app: Express,
  accessToken: string,
  password: string,
): Promise<string> {
  const res = await request(app)
    .post('/api/v1/auth/step-up')
    .set('Authorization', `Bearer ${accessToken}`)
    .send({ password });
  if (res.status !== 200) {
    throw new Error(`step-up failed (${res.status}): ${JSON.stringify(res.body)}`);
  }
  return (res.body as { stepUpToken: string }).stepUpToken;
}
