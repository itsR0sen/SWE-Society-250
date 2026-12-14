import crypto from 'node:crypto';
import type pg from 'pg';
import { z } from 'zod';
import { env } from '../config/env.js';
import { withTransaction } from '../db/pool.js';
import {
  generateOtpCode,
  generateRefreshToken,
  hashOtp,
  hashPassword,
  hashRefreshToken,
  safeTimingEqual,
  signAccessToken,
  signStepUpToken,
  verifyPassword,
  type OtpPurpose,
} from '../lib/crypto.js';
import {
  AppError,
  BadRequestError,
  ConflictError,
  ForbiddenError,
  NotFoundError,
  TooManyRequestsError,
  UnauthorizedError,
  UnprocessableError,
} from '../lib/errors.js';
import {
  classifyEmail,
  normalizeEmail,
  validateAlumniRegNo,
  validatePassword,
  type PersonKind,
  type PersonRole,
  type UserStatus,
} from '../lib/identity.js';
import type { Mailer } from '../lib/mailer.js';
import {
  nfcTrimmedString,
  optionalSafeHttpsUrlOrEmpty,
  parseKindScopedBody,
  socialLinksSchema,
} from '../lib/validation.js';
import type { DbQueryable } from './audit.service.js';
import { getPublicSettings } from './settings.service.js';

const OTP_TTL_MINUTES = 10;
const OTP_MAX_ATTEMPTS = 5;
const OTP_COOLDOWN_SECONDS = 60;
const OTP_HOURLY_CAP = 5;
const LOGIN_MAX_FAILURES = 8;
const LOGIN_LOCK_MINUTES = 15;

export interface SessionUser {
  userId: string;
  personId: string;
  email: string;
  kind: PersonKind;
  status: UserStatus;
  emailVerified: boolean;
  onboardingComplete: boolean;
  roles: PersonRole[];
  isPrimaryAdmin: boolean;
  isCommitteeMember: boolean;
  isPaidMember: boolean;
  memberCode: string | null;
  fullName: string;
  regNo: string | null;
  session: string | null;
  deptCode: string | null;
  designation: string;
  company: string;
  jobRole: string;
  location: string;
  domain: string;
  openToMentor: boolean;
  bio: string;
  skills: string[];
  links: Record<string, string>;
  photoUrl: string;
  createdAt: string;
}

export interface AuthTokensResult {
  accessToken: string;
  refreshToken: string;
  expiresInSec: number;
  user: SessionUser;
}

export type IdentifyResult =
  | {
      action: 'login';
      kind: PersonKind;
      email: string;
    }
  | {
      action: 'resend_otp';
      kind: PersonKind;
      email: string;
      cooldownSecRemaining: number;
    }
  | {
      action: 'signup';
      kind: PersonKind;
      email: string;
      derived: {
        regNo: string | null;
        session: string | null;
        deptCode: string | null;
      };
    };

export interface SignupResult {
  userId: string;
  personId: string;
  email: string;
  kind: PersonKind;
  status: UserStatus;
  emailVerified: boolean;
  message: string;
}

interface SessionUserRow {
  user_id: string;
  person_id: string;
  email: string;
  kind: PersonKind;
  status: UserStatus;
  email_verified: boolean;
  onboarding_complete: boolean;
  token_version: number;
  roles: PersonRole[] | null;
  is_primary_admin: boolean;
  is_committee_member: boolean;
  has_active_membership: boolean;
  member_code: string | null;
  full_name: string;
  reg_no: string | null;
  session: string | null;
  dept_code: string | null;
  designation: string;
  company: string;
  job_role: string;
  location: string;
  domain: string;
  open_to_mentor: boolean;
  bio: string;
  skills: string[];
  links: Record<string, string>;
  photo_url: string;
  created_at: Date | string;
}

function mapSessionUserRow(row: SessionUserRow): SessionUser {
  const isCommitteeMember = Boolean(row.is_committee_member);
  const isPaidMember = Boolean(row.has_active_membership) || isCommitteeMember;
  return {
    userId: row.user_id,
    personId: row.person_id,
    email: row.email,
    kind: row.kind,
    status: row.status,
    emailVerified: row.email_verified,
    onboardingComplete: row.onboarding_complete,
    roles: (row.roles ?? []) as PersonRole[],
    isPrimaryAdmin: Boolean(row.is_primary_admin),
    isCommitteeMember,
    isPaidMember,
    memberCode: row.member_code,
    fullName: row.full_name,
    regNo: row.reg_no,
    session: row.session,
    deptCode: row.dept_code,
    designation: row.designation,
    company: row.company,
    jobRole: row.job_role,
    location: row.location,
    domain: row.domain,
    openToMentor: row.open_to_mentor,
    bio: row.bio,
    skills: row.skills ?? [],
    links: row.links ?? {},
    photoUrl: row.photo_url,
    createdAt:
      row.created_at instanceof Date
        ? row.created_at.toISOString()
        : new Date(row.created_at).toISOString(),
  };
}

export async function loadSessionUser(
  db: DbQueryable,
  userId: string,
): Promise<{ user: SessionUser; tokenVersion: number }> {
  const res = await db.query<SessionUserRow>(
    `SELECT
       u.id AS user_id,
       u.person_id,
       u.email,
       p.kind,
       u.status,
       u.email_verified,
       u.onboarding_complete,
       u.token_version,
       COALESCE(
         (SELECT array_agg(pr.role ORDER BY pr.role)
          FROM person_roles pr
          WHERE pr.person_id = p.id),
         '{}'::text[]
       ) AS roles,
       EXISTS (
         SELECT 1 FROM society_state ss
         WHERE ss.id = 1 AND ss.primary_admin_person_id = p.id
       ) AS is_primary_admin,
       EXISTS (
         SELECT 1
         FROM committee_members cm
         JOIN committee_terms ct ON ct.id = cm.term_id
         WHERE cm.person_id = p.id AND ct.status = 'active'
       ) AS is_committee_member,
       (m.status = 'active' AND (m.paid_until IS NULL OR m.paid_until >= CURRENT_DATE)) AS has_active_membership,
       m.member_code,
       p.full_name,
       p.reg_no,
       p.session,
       p.dept_code,
       p.designation,
       p.company,
       p.job_role,
       p.location,
       p.domain,
       p.open_to_mentor,
       p.bio,
       p.skills,
       p.links,
       p.photo_url,
       u.created_at
     FROM users u
     JOIN persons p ON p.id = u.person_id
     LEFT JOIN memberships m ON m.person_id = p.id
     WHERE u.id = $1`,
    [userId],
  );

  const row = res.rows[0];
  if (!row) {
    throw new NotFoundError('user_not_found', 'User account not found.');
  }

  return {
    user: mapSessionUserRow(row),
    tokenVersion: row.token_version,
  };
}

async function getOtpRateWindow(
  db: DbQueryable,
  userId: string,
  purpose: OtpPurpose,
): Promise<{ recentCount: number; cooldownSecRemaining: number; hourlyResetSec: number }> {
  const res = await db.query<{ created_at: Date | string }>(
    `SELECT created_at
     FROM email_otps
     WHERE user_id = $1
       AND purpose = $2
       AND created_at >= NOW() - interval '1 hour'
     ORDER BY created_at DESC`,
    [userId, purpose],
  );

  const nowMs = Date.now();
  const recentCount = res.rows.length;
  const latest = res.rows[0];
  let cooldownSecRemaining = 0;

  if (latest) {
    const latestMs = new Date(latest.created_at).getTime();
    const diffMs = latestMs + OTP_COOLDOWN_SECONDS * 1000 - nowMs;
    if (diffMs > 0) {
      cooldownSecRemaining = Math.ceil(diffMs / 1000);
    }
  }

  const oldest = res.rows[res.rows.length - 1];
  let hourlyResetSec = 0;
  if (oldest) {
    const oldestMs = new Date(oldest.created_at).getTime();
    const diffMs = oldestMs + 3600 * 1000 - nowMs;
    if (diffMs > 0) {
      hourlyResetSec = Math.ceil(diffMs / 1000);
    }
  }

  return { recentCount, cooldownSecRemaining, hourlyResetSec };
}

async function insertOtpRecord(
  db: DbQueryable,
  userId: string,
  purpose: OtpPurpose,
): Promise<string> {
  const otp = generateOtpCode();
  const otpHash = hashOtp(otp, userId, purpose);
  await db.query(
    `INSERT INTO email_otps (user_id, purpose, otp_hash, expires_at)
     VALUES ($1, $2, $3, NOW() + ($4 || ' minutes')::interval)`,
    [userId, purpose, otpHash, String(OTP_TTL_MINUTES)],
  );
  return otp;
}

async function createRefreshTokenRow(
  db: DbQueryable,
  userId: string,
  familyId: string,
  userAgent: string,
): Promise<{ id: string; rawToken: string }> {
  const id = crypto.randomUUID();
  const rawToken = generateRefreshToken();
  const tokenHash = hashRefreshToken(rawToken);
  await db.query(
    `INSERT INTO refresh_tokens (id, user_id, family_id, token_hash, user_agent, expires_at)
     VALUES ($1, $2, $3, $4, $5, NOW() + ($6 || ' days')::interval)`,
    [id, userId, familyId, tokenHash, userAgent.slice(0, 300), String(env.REFRESH_TOKEN_TTL_DAYS)],
  );
  return { id, rawToken };
}

export async function identify(
  pool: pg.Pool,
  mailer: Mailer,
  rawEmail: string,
): Promise<IdentifyResult> {
  const settings = await getPublicSettings(pool);
  const classified = classifyEmail(rawEmail, settings);

  const userRes = await pool.query<{
    id: string;
    status: UserStatus;
    email_verified: boolean;
    full_name: string;
  }>(
    `SELECT u.id, u.status, u.email_verified, p.full_name
     FROM users u
     JOIN persons p ON p.id = u.person_id
     WHERE u.email = $1`,
    [classified.email],
  );

  const existing = userRes.rows[0];
  if (!existing) {
    return {
      action: 'signup',
      kind: classified.kind,
      email: classified.email,
      derived: {
        regNo: classified.regNo,
        session: classified.session,
        deptCode: classified.deptCode,
      },
    };
  }

  if (existing.status === 'suspended') {
    throw new ForbiddenError('account_suspended', 'Your account has been suspended.');
  }

  if (!existing.email_verified) {
    const rate = await getOtpRateWindow(pool, existing.id, 'signup_verify');
    if (rate.cooldownSecRemaining > 0) {
      return {
        action: 'resend_otp',
        kind: classified.kind,
        email: classified.email,
        cooldownSecRemaining: rate.cooldownSecRemaining,
      };
    }
    if (rate.recentCount >= OTP_HOURLY_CAP) {
      return {
        action: 'resend_otp',
        kind: classified.kind,
        email: classified.email,
        cooldownSecRemaining: Math.max(1, rate.hourlyResetSec),
      };
    }

    const otp = await insertOtpRecord(pool, existing.id, 'signup_verify');
    await mailer.sendOtpEmail({
      to: classified.email,
      otp,
      purpose: 'signup_verify',
      fullName: existing.full_name,
    });

    return {
      action: 'resend_otp',
      kind: classified.kind,
      email: classified.email,
      cooldownSecRemaining: OTP_COOLDOWN_SECONDS,
    };
  }

  return {
    action: 'login',
    kind: classified.kind,
    email: classified.email,
  };
}

export async function signup(
  pool: pg.Pool,
  mailer: Mailer,
  input: { email: string; password: string; fullName: string },
): Promise<SignupResult> {
  const settings = await getPublicSettings(pool);
  const classified = classifyEmail(input.email, settings);
  const fullName = input.fullName.normalize('NFC').trim();
  const validPassword = validatePassword(input.password, [classified.email, fullName]);
  const passwordHash = await hashPassword(validPassword);

  const txResult = await withTransaction(async (client) => {
    let personRes = await client.query<{
      id: string;
      kind: PersonKind;
      email: string | null;
      reg_no: string | null;
      session: string | null;
      dept_code: string | null;
    }>(
      `SELECT id, kind, email, reg_no, session, dept_code
       FROM persons
       WHERE email = $1
       FOR UPDATE`,
      [classified.email],
    );

    let matchedByRegNo = false;
    if (personRes.rows.length === 0 && classified.kind === 'student' && classified.regNo) {
      personRes = await client.query<{
        id: string;
        kind: PersonKind;
        email: string | null;
        reg_no: string | null;
        session: string | null;
        dept_code: string | null;
      }>(
        `SELECT id, kind, email, reg_no, session, dept_code
         FROM persons
         WHERE reg_no = $1
         FOR UPDATE`,
        [classified.regNo],
      );
      matchedByRegNo = personRes.rows.length > 0;
    }

    let personId: string;
    const existingPerson = personRes.rows[0];

    if (existingPerson) {
      const existingUserRes = await client.query<{ id: string }>(
        `SELECT id FROM users WHERE person_id = $1 FOR UPDATE`,
        [existingPerson.id],
      );
      if (existingUserRes.rows.length > 0) {
        throw new ConflictError('account_exists', 'An account already exists for this person.');
      }

      if (
        matchedByRegNo &&
        existingPerson.email !== null &&
        existingPerson.email !== classified.email
      ) {
        throw new ConflictError(
          'reg_no_email_conflict',
          'This registration number is already linked to a different email address.',
        );
      }

      if (existingPerson.kind !== classified.kind) {
        throw new UnprocessableError(
          'person_kind_mismatch',
          `Existing person record has kind "${existingPerson.kind}" which does not match "${classified.kind}".`,
        );
      }

      await client.query(
        `UPDATE persons
         SET email = COALESCE(email, $1),
             reg_no = COALESCE(reg_no, $2),
             session = COALESCE(session, $3),
             dept_code = COALESCE(dept_code, $4)
         WHERE id = $5`,
        [
          classified.email,
          classified.regNo,
          classified.session,
          classified.deptCode,
          existingPerson.id,
        ],
      );
      personId = existingPerson.id;
    } else {
      const insertPersonRes = await client.query<{ id: string }>(
        `INSERT INTO persons (full_name, kind, email, reg_no, session, dept_code)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING id`,
        [
          fullName,
          classified.kind,
          classified.email,
          classified.regNo,
          classified.session,
          classified.deptCode,
        ],
      );
      const inserted = insertPersonRes.rows[0];
      if (!inserted) {
        throw new Error('Failed to create person record.');
      }
      personId = inserted.id;
    }

    const userInsertRes = await client.query<{ id: string }>(
      `INSERT INTO users (person_id, email, password_hash, status, email_verified, onboarding_complete)
       VALUES ($1, $2, $3, 'unverified', FALSE, FALSE)
       RETURNING id`,
      [personId, classified.email, passwordHash],
    );
    const userRow = userInsertRes.rows[0];
    if (!userRow) {
      throw new Error('Failed to create user record.');
    }

    const otp = await insertOtpRecord(client, userRow.id, 'signup_verify');

    return {
      userId: userRow.id,
      personId,
      otp,
    };
  }, pool);

  await mailer.sendOtpEmail({
    to: classified.email,
    otp: txResult.otp,
    purpose: 'signup_verify',
    fullName,
  });

  return {
    userId: txResult.userId,
    personId: txResult.personId,
    email: classified.email,
    kind: classified.kind,
    status: 'unverified',
    emailVerified: false,
    message: 'Account created. Please verify the 6-digit OTP sent to your email.',
  };
}

type DiscriminatedResult<T> =
  | { ok: true; data: T }
  | { ok: false; error: AppError };

export async function verifyOtp(
  pool: pg.Pool,
  input: { email: string; otp: string },
  userAgent = '',
): Promise<AuthTokensResult> {
  const email = normalizeEmail(input.email);

  const txResult = await withTransaction<
    DiscriminatedResult<{ userId: string; rawRefreshToken: string }>
  >(async (client) => {
    const userRes = await client.query<{
      id: string;
      person_id: string;
      status: UserStatus;
      email_verified: boolean;
      kind: PersonKind;
    }>(
      `SELECT u.id, u.person_id, u.status, u.email_verified, p.kind
       FROM users u
       JOIN persons p ON p.id = u.person_id
       WHERE u.email = $1
       FOR UPDATE OF u`,
      [email],
    );

    const user = userRes.rows[0];
    if (!user) {
      return { ok: false, error: new BadRequestError('invalid_otp', 'Invalid verification code.') };
    }

    if (user.status === 'suspended') {
      return {
        ok: false,
        error: new ForbiddenError('account_suspended', 'Your account has been suspended.'),
      };
    }

    const otpRes = await client.query<{
      id: string;
      otp_hash: string;
      attempts: number;
      is_expired: boolean;
    }>(
      `SELECT id, otp_hash, attempts, (expires_at <= NOW()) AS is_expired
       FROM email_otps
       WHERE user_id = $1
         AND purpose = 'signup_verify'
         AND consumed_at IS NULL
       ORDER BY created_at DESC
       LIMIT 1
       FOR UPDATE`,
      [user.id],
    );

    const otpRow = otpRes.rows[0];
    if (!otpRow) {
      return { ok: false, error: new BadRequestError('invalid_otp', 'No active verification code found.') };
    }
    if (otpRow.is_expired) {
      return { ok: false, error: new BadRequestError('otp_expired', 'Verification code has expired.') };
    }
    if (otpRow.attempts >= OTP_MAX_ATTEMPTS) {
      return {
        ok: false,
        error: new TooManyRequestsError('otp_max_attempts', 'Maximum OTP verification attempts exceeded.'),
      };
    }

    const expectedHash = hashOtp(input.otp, user.id, 'signup_verify');
    if (!safeTimingEqual(otpRow.otp_hash, expectedHash)) {
      await client.query(`UPDATE email_otps SET attempts = attempts + 1 WHERE id = $1`, [otpRow.id]);
      return { ok: false, error: new BadRequestError('invalid_otp', 'Invalid verification code.') };
    }

    await client.query(`UPDATE email_otps SET consumed_at = NOW() WHERE id = $1`, [otpRow.id]);

    const nextStatus: UserStatus = user.kind === 'alumni' ? 'pending_approval' : 'active';
    await client.query(
      `UPDATE users
       SET email_verified = TRUE,
           status = CASE WHEN status = 'unverified' THEN $1 ELSE status END
       WHERE id = $2`,
      [nextStatus, user.id],
    );

    const familyId = crypto.randomUUID();
    const { rawToken } = await createRefreshTokenRow(client, user.id, familyId, userAgent);

    return {
      ok: true,
      data: {
        userId: user.id,
        rawRefreshToken: rawToken,
      },
    };
  }, pool);

  if (!txResult.ok) {
    throw txResult.error;
  }

  const loaded = await loadSessionUser(pool, txResult.data.userId);
  const accessToken = signAccessToken({
    sub: loaded.user.userId,
    personId: loaded.user.personId,
    tv: loaded.tokenVersion,
  });

  return {
    accessToken,
    refreshToken: txResult.data.rawRefreshToken,
    expiresInSec: env.ACCESS_TOKEN_TTL_MIN * 60,
    user: loaded.user,
  };
}

export async function resendOtp(
  pool: pg.Pool,
  mailer: Mailer,
  input: { email: string; purpose: OtpPurpose },
): Promise<{ sent: boolean; cooldownSec: number }> {
  const email = normalizeEmail(input.email);

  const userRes = await pool.query<{
    id: string;
    status: UserStatus;
    email_verified: boolean;
    full_name: string;
  }>(
    `SELECT u.id, u.status, u.email_verified, p.full_name
     FROM users u
     JOIN persons p ON p.id = u.person_id
     WHERE u.email = $1`,
    [email],
  );

  const user = userRes.rows[0];

  if (input.purpose === 'password_reset') {
    if (!user || user.status === 'suspended') {
      return { sent: true, cooldownSec: OTP_COOLDOWN_SECONDS };
    }
  } else {
    if (!user) {
      throw new NotFoundError('user_not_found', 'Account not found.');
    }
    if (user.status === 'suspended') {
      throw new ForbiddenError('account_suspended', 'Your account has been suspended.');
    }
    if (user.email_verified) {
      throw new ConflictError('already_verified', 'Email is already verified.');
    }
  }

  const rate = await getOtpRateWindow(pool, user.id, input.purpose);
  if (rate.cooldownSecRemaining > 0) {
    throw new TooManyRequestsError(
      'otp_cooldown',
      `Please wait ${rate.cooldownSecRemaining} seconds before requesting a new code.`,
      { retryAfterSec: rate.cooldownSecRemaining },
    );
  }
  if (rate.recentCount >= OTP_HOURLY_CAP) {
    throw new TooManyRequestsError(
      'otp_rate_limited',
      'Hourly OTP request limit reached. Please try again later.',
      { retryAfterSec: rate.hourlyResetSec },
    );
  }

  const otp = await insertOtpRecord(pool, user.id, input.purpose);
  await mailer.sendOtpEmail({
    to: email,
    otp,
    purpose: input.purpose,
    fullName: user.full_name,
  });

  return { sent: true, cooldownSec: OTP_COOLDOWN_SECONDS };
}

export async function login(
  pool: pg.Pool,
  input: { email: string; password: string },
  userAgent = '',
): Promise<AuthTokensResult> {
  const email = normalizeEmail(input.email);
  const password = input.password.normalize('NFC');

  const txResult = await withTransaction<
    DiscriminatedResult<{ userId: string; rawRefreshToken: string }>
  >(async (client) => {
    const userRes = await client.query<{
      id: string;
      password_hash: string;
      email_verified: boolean;
      status: UserStatus;
      failed_login_attempts: number;
      is_locked: boolean;
    }>(
      `SELECT id, password_hash, email_verified, status, failed_login_attempts,
              (locked_until IS NOT NULL AND locked_until > NOW()) AS is_locked
       FROM users
       WHERE email = $1
       FOR UPDATE`,
      [email],
    );

    const user = userRes.rows[0];
    if (!user) {
      return {
        ok: false,
        error: new UnauthorizedError('invalid_credentials', 'Invalid email or password.'),
      };
    }

    if (user.status === 'suspended') {
      return {
        ok: false,
        error: new ForbiddenError('account_suspended', 'Your account has been suspended.'),
      };
    }

    if (user.is_locked) {
      return {
        ok: false,
        error: new TooManyRequestsError(
          'account_locked',
          'Account temporarily locked due to too many failed login attempts. Try again in 15 minutes.',
        ),
      };
    }

    const passwordMatches = await verifyPassword(user.password_hash, password);
    if (!passwordMatches) {
      const nextFailures = user.failed_login_attempts + 1;
      if (nextFailures >= LOGIN_MAX_FAILURES) {
        await client.query(
          `UPDATE users
           SET failed_login_attempts = $1,
               locked_until = NOW() + ($2 || ' minutes')::interval
           WHERE id = $3`,
          [nextFailures, String(LOGIN_LOCK_MINUTES), user.id],
        );
        return {
          ok: false,
          error: new TooManyRequestsError(
            'account_locked',
            'Account temporarily locked due to too many failed login attempts. Try again in 15 minutes.',
          ),
        };
      }

      await client.query(
        `UPDATE users SET failed_login_attempts = $1 WHERE id = $2`,
        [nextFailures, user.id],
      );
      return {
        ok: false,
        error: new UnauthorizedError('invalid_credentials', 'Invalid email or password.'),
      };
    }

    if (!user.email_verified) {
      return {
        ok: false,
        error: new ForbiddenError('email_not_verified', 'Please verify your email address before signing in.'),
      };
    }

    await client.query(
      `UPDATE users
       SET failed_login_attempts = 0,
           locked_until = NULL,
           last_sign_in_at = NOW()
       WHERE id = $1`,
      [user.id],
    );

    const familyId = crypto.randomUUID();
    const { rawToken } = await createRefreshTokenRow(client, user.id, familyId, userAgent);

    return {
      ok: true,
      data: {
        userId: user.id,
        rawRefreshToken: rawToken,
      },
    };
  }, pool);

  if (!txResult.ok) {
    throw txResult.error;
  }

  const loaded = await loadSessionUser(pool, txResult.data.userId);
  const accessToken = signAccessToken({
    sub: loaded.user.userId,
    personId: loaded.user.personId,
    tv: loaded.tokenVersion,
  });

  return {
    accessToken,
    refreshToken: txResult.data.rawRefreshToken,
    expiresInSec: env.ACCESS_TOKEN_TTL_MIN * 60,
    user: loaded.user,
  };
}

export async function refreshSession(
  pool: pg.Pool,
  rawRefreshToken: string,
  userAgent = '',
): Promise<AuthTokensResult> {
  const tokenHash = hashRefreshToken(rawRefreshToken);

  const txResult = await withTransaction<
    DiscriminatedResult<{ userId: string; rawRefreshToken: string }>
  >(async (client) => {
    const tokenRes = await client.query<{
      id: string;
      user_id: string;
      family_id: string;
      revoked_at: Date | null;
      is_expired: boolean;
    }>(
      `SELECT id, user_id, family_id, revoked_at, (expires_at <= NOW()) AS is_expired
       FROM refresh_tokens
       WHERE token_hash = $1
       FOR UPDATE`,
      [tokenHash],
    );

    const tokenRow = tokenRes.rows[0];
    if (!tokenRow) {
      return {
        ok: false,
        error: new UnauthorizedError('invalid_refresh_token', 'Invalid refresh token.'),
      };
    }

    if (tokenRow.revoked_at !== null) {
      // Reuse of a revoked token invalidates the entire token family.
      await client.query(
        `UPDATE refresh_tokens
         SET revoked_at = COALESCE(revoked_at, NOW())
         WHERE family_id = $1`,
        [tokenRow.family_id],
      );
      return {
        ok: false,
        error: new UnauthorizedError(
          'refresh_token_reused',
          'Refresh token reuse detected. Session family has been revoked.',
        ),
      };
    }

    if (tokenRow.is_expired) {
      return {
        ok: false,
        error: new UnauthorizedError('refresh_token_expired', 'Refresh token has expired.'),
      };
    }

    const userRes = await client.query<{ status: UserStatus }>(
      `SELECT status FROM users WHERE id = $1 FOR UPDATE`,
      [tokenRow.user_id],
    );
    const user = userRes.rows[0];
    if (!user) {
      return {
        ok: false,
        error: new UnauthorizedError('unauthorized', 'User account not found.'),
      };
    }
    if (user.status === 'suspended') {
      return {
        ok: false,
        error: new ForbiddenError('account_suspended', 'Your account has been suspended.'),
      };
    }

    const next = await createRefreshTokenRow(client, tokenRow.user_id, tokenRow.family_id, userAgent);
    await client.query(
      `UPDATE refresh_tokens
       SET revoked_at = NOW(), replaced_by_id = $1
       WHERE id = $2`,
      [next.id, tokenRow.id],
    );

    return {
      ok: true,
      data: {
        userId: tokenRow.user_id,
        rawRefreshToken: next.rawToken,
      },
    };
  }, pool);

  if (!txResult.ok) {
    throw txResult.error;
  }

  const loaded = await loadSessionUser(pool, txResult.data.userId);
  const accessToken = signAccessToken({
    sub: loaded.user.userId,
    personId: loaded.user.personId,
    tv: loaded.tokenVersion,
  });

  return {
    accessToken,
    refreshToken: txResult.data.rawRefreshToken,
    expiresInSec: env.ACCESS_TOKEN_TTL_MIN * 60,
    user: loaded.user,
  };
}

export async function logout(pool: pg.Pool, rawRefreshToken: string): Promise<void> {
  const tokenHash = hashRefreshToken(rawRefreshToken);
  await pool.query(
    `UPDATE refresh_tokens
     SET revoked_at = COALESCE(revoked_at, NOW())
     WHERE family_id = (
       SELECT family_id FROM refresh_tokens WHERE token_hash = $1
     )`,
    [tokenHash],
  );
}

export async function forgotPassword(
  pool: pg.Pool,
  mailer: Mailer,
  rawEmail: string,
): Promise<{ message: string }> {
  const email = normalizeEmail(rawEmail);

  const userRes = await pool.query<{
    id: string;
    status: UserStatus;
    full_name: string;
  }>(
    `SELECT u.id, u.status, p.full_name
     FROM users u
     JOIN persons p ON p.id = u.person_id
     WHERE u.email = $1`,
    [email],
  );

  const user = userRes.rows[0];
  if (user && user.status !== 'suspended') {
    const rate = await getOtpRateWindow(pool, user.id, 'password_reset');
    if (rate.cooldownSecRemaining === 0 && rate.recentCount < OTP_HOURLY_CAP) {
      const otp = await insertOtpRecord(pool, user.id, 'password_reset');
      await mailer.sendOtpEmail({
        to: email,
        otp,
        purpose: 'password_reset',
        fullName: user.full_name,
      });
    }
  }

  return {
    message: 'If an account exists for that email, a password reset code has been sent.',
  };
}

export async function resetPassword(
  pool: pg.Pool,
  input: { email: string; otp: string; newPassword: string },
): Promise<{ message: string }> {
  const email = normalizeEmail(input.email);

  const txResult = await withTransaction<DiscriminatedResult<null>>(async (client) => {
    const userRes = await client.query<{
      id: string;
      status: UserStatus;
      full_name: string;
    }>(
      `SELECT u.id, u.status, p.full_name
       FROM users u
       JOIN persons p ON p.id = u.person_id
       WHERE u.email = $1
       FOR UPDATE OF u`,
      [email],
    );

    const user = userRes.rows[0];
    if (!user) {
      return { ok: false, error: new BadRequestError('invalid_otp', 'Invalid reset code.') };
    }
    if (user.status === 'suspended') {
      return {
        ok: false,
        error: new ForbiddenError('account_suspended', 'Your account has been suspended.'),
      };
    }

    const otpRes = await client.query<{
      id: string;
      otp_hash: string;
      attempts: number;
      is_expired: boolean;
    }>(
      `SELECT id, otp_hash, attempts, (expires_at <= NOW()) AS is_expired
       FROM email_otps
       WHERE user_id = $1
         AND purpose = 'password_reset'
         AND consumed_at IS NULL
       ORDER BY created_at DESC
       LIMIT 1
       FOR UPDATE`,
      [user.id],
    );

    const otpRow = otpRes.rows[0];
    if (!otpRow) {
      return { ok: false, error: new BadRequestError('invalid_otp', 'No active reset code found.') };
    }
    if (otpRow.is_expired) {
      return { ok: false, error: new BadRequestError('otp_expired', 'Reset code has expired.') };
    }
    if (otpRow.attempts >= OTP_MAX_ATTEMPTS) {
      return {
        ok: false,
        error: new TooManyRequestsError('otp_max_attempts', 'Maximum OTP verification attempts exceeded.'),
      };
    }

    const expectedHash = hashOtp(input.otp, user.id, 'password_reset');
    if (!safeTimingEqual(otpRow.otp_hash, expectedHash)) {
      await client.query(`UPDATE email_otps SET attempts = attempts + 1 WHERE id = $1`, [otpRow.id]);
      return { ok: false, error: new BadRequestError('invalid_otp', 'Invalid reset code.') };
    }

    const validPassword = validatePassword(input.newPassword, [email, user.full_name]);
    const passwordHash = await hashPassword(validPassword);

    await client.query(`UPDATE email_otps SET consumed_at = NOW() WHERE id = $1`, [otpRow.id]);
    await client.query(
      `UPDATE users
       SET password_hash = $1,
           token_version = token_version + 1,
           failed_login_attempts = 0,
           locked_until = NULL
       WHERE id = $2`,
      [passwordHash, user.id],
    );
    await client.query(
      `UPDATE refresh_tokens
       SET revoked_at = COALESCE(revoked_at, NOW())
       WHERE user_id = $1 AND revoked_at IS NULL`,
      [user.id],
    );

    return { ok: true, data: null };
  }, pool);

  if (!txResult.ok) {
    throw txResult.error;
  }

  return { message: 'Password has been reset successfully.' };
}

export async function stepUp(
  pool: pg.Pool,
  userId: string,
  password: string,
): Promise<{ stepUpToken: string; expiresInSec: number }> {
  const res = await pool.query<{ password_hash: string; status: UserStatus }>(
    `SELECT password_hash, status FROM users WHERE id = $1`,
    [userId],
  );
  const user = res.rows[0];
  if (!user) {
    throw new UnauthorizedError('unauthorized', 'Account not found.');
  }
  if (user.status === 'suspended') {
    throw new ForbiddenError('account_suspended', 'Your account has been suspended.');
  }

  const matches = await verifyPassword(user.password_hash, password.normalize('NFC'));
  if (!matches) {
    throw new UnauthorizedError('invalid_credentials', 'Invalid password.');
  }

  const stepUpToken = signStepUpToken(userId);
  return {
    stepUpToken,
    expiresInSec: env.STEPUP_TOKEN_TTL_SEC,
  };
}

export async function changePassword(
  pool: pg.Pool,
  userId: string,
  input: { currentPassword: string; newPassword: string },
): Promise<{ message: string }> {
  const res = await pool.query<{
    password_hash: string;
    email: string;
    full_name: string;
  }>(
    `SELECT u.password_hash, u.email, p.full_name
     FROM users u
     JOIN persons p ON p.id = u.person_id
     WHERE u.id = $1`,
    [userId],
  );
  const user = res.rows[0];
  if (!user) {
    throw new UnauthorizedError('unauthorized', 'Account not found.');
  }

  const matches = await verifyPassword(user.password_hash, input.currentPassword.normalize('NFC'));
  if (!matches) {
    throw new UnauthorizedError('invalid_credentials', 'Current password is incorrect.');
  }

  const validPassword = validatePassword(input.newPassword, [user.email, user.full_name]);
  const passwordHash = await hashPassword(validPassword);

  await withTransaction(async (client) => {
    await client.query(
      `UPDATE users
       SET password_hash = $1,
           token_version = token_version + 1
       WHERE id = $2`,
      [passwordHash, userId],
    );
    await client.query(
      `UPDATE refresh_tokens
       SET revoked_at = COALESCE(revoked_at, NOW())
       WHERE user_id = $1 AND revoked_at IS NULL`,
      [userId],
    );
  }, pool);

  return { message: 'Password updated successfully.' };
}

const commonProfileFields = {
  bio: nfcTrimmedString(0, 300).optional(),
  skills: z.array(nfcTrimmedString(1, 40)).max(5).optional(),
  links: socialLinksSchema.optional(),
  photoUrl: optionalSafeHttpsUrlOrEmpty.optional(),
};

const studentOnboardingSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120),
    ...commonProfileFields,
  })
  .strict();

const facultyOnboardingSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120),
    designation: nfcTrimmedString(2, 120),
    ...commonProfileFields,
  })
  .strict();

const alumniOnboardingSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120),
    regNo: z
      .string()
      .transform((v) => v.normalize('NFC').trim())
      .refine((v) => /^\d{10}$/.test(v), 'regNo must be a 10-digit number.'),
    session: nfcTrimmedString(4, 20).optional(),
    company: nfcTrimmedString(0, 120).optional(),
    jobRole: nfcTrimmedString(0, 120).optional(),
    location: nfcTrimmedString(0, 120).optional(),
    domain: nfcTrimmedString(0, 120).optional(),
    openToMentor: z.boolean().optional(),
    ...commonProfileFields,
  })
  .strict();

const studentPatchSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120).optional(),
    ...commonProfileFields,
  })
  .strict();

const facultyPatchSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120).optional(),
    designation: nfcTrimmedString(2, 120).optional(),
    ...commonProfileFields,
  })
  .strict();

const alumniPatchSchema = z
  .object({
    fullName: nfcTrimmedString(2, 120).optional(),
    company: nfcTrimmedString(0, 120).optional(),
    jobRole: nfcTrimmedString(0, 120).optional(),
    location: nfcTrimmedString(0, 120).optional(),
    domain: nfcTrimmedString(0, 120).optional(),
    openToMentor: z.boolean().optional(),
    ...commonProfileFields,
  })
  .strict();

export async function completeOnboarding(
  pool: pg.Pool,
  userId: string,
  rawBody: unknown,
): Promise<SessionUser> {
  const settings = await getPublicSettings(pool);

  await withTransaction(async (client) => {
    const userRes = await client.query<{
      user_id: string;
      person_id: string;
      email: string;
      email_verified: boolean;
      status: UserStatus;
      kind: PersonKind;
      bio: string;
      skills: string[];
      links: Record<string, string>;
      photo_url: string;
      company: string;
      job_role: string;
      location: string;
      domain: string;
      open_to_mentor: boolean;
    }>(
      `SELECT u.id AS user_id, u.person_id, u.email, u.email_verified, u.status,
              p.kind, p.bio, p.skills, p.links, p.photo_url,
              p.company, p.job_role, p.location, p.domain, p.open_to_mentor
       FROM users u
       JOIN persons p ON p.id = u.person_id
       WHERE u.id = $1
       FOR UPDATE`,
      [userId],
    );

    const current = userRes.rows[0];
    if (!current) {
      throw new NotFoundError('user_not_found', 'User account not found.');
    }
    if (!current.email_verified) {
      throw new ForbiddenError('email_not_verified', 'Email verification is required before onboarding.');
    }
    if (current.status === 'suspended') {
      throw new ForbiddenError('account_suspended', 'Account is suspended.');
    }

    if (current.kind === 'student') {
      const data = parseKindScopedBody('student', studentOnboardingSchema, rawBody);
      await client.query(
        `UPDATE persons
         SET full_name = $1,
             bio = COALESCE($2, bio),
             skills = COALESCE($3, skills),
             links = COALESCE($4::jsonb, links),
             photo_url = COALESCE($5, photo_url)
         WHERE id = $6`,
        [
          data.fullName,
          data.bio ?? null,
          data.skills ?? null,
          data.links ? JSON.stringify(data.links) : null,
          data.photoUrl ?? null,
          current.person_id,
        ],
      );
      await client.query(`UPDATE users SET onboarding_complete = TRUE WHERE id = $1`, [userId]);
      return;
    }

    if (current.kind === 'faculty') {
      const data = parseKindScopedBody('faculty', facultyOnboardingSchema, rawBody);
      await client.query(
        `UPDATE persons
         SET full_name = $1,
             designation = $2,
             bio = COALESCE($3, bio),
             skills = COALESCE($4, skills),
             links = COALESCE($5::jsonb, links),
             photo_url = COALESCE($6, photo_url)
         WHERE id = $7`,
        [
          data.fullName,
          data.designation,
          data.bio ?? null,
          data.skills ?? null,
          data.links ? JSON.stringify(data.links) : null,
          data.photoUrl ?? null,
          current.person_id,
        ],
      );
      await client.query(`UPDATE users SET onboarding_complete = TRUE WHERE id = $1`, [userId]);
      return;
    }

    // Alumni onboarding + optional unlinked person merge
    const data = parseKindScopedBody('alumni', alumniOnboardingSchema, rawBody);
    const validatedReg = validateAlumniRegNo(data.regNo, settings);

    if (data.session !== undefined && data.session !== validatedReg.session) {
      throw new UnprocessableError(
        'invalid_session',
        `Provided session "${data.session}" does not match registration number session "${validatedReg.session}".`,
      );
    }

    const otherRes = await client.query<{
      id: string;
      kind: PersonKind;
      email: string | null;
    }>(
      `SELECT id, kind, email
       FROM persons
       WHERE reg_no = $1 AND id <> $2
       FOR UPDATE`,
      [validatedReg.regNo, current.person_id],
    );

    const other = otherRes.rows[0];
    if (other) {
      const otherUserRes = await client.query<{ id: string }>(
        `SELECT id FROM users WHERE person_id = $1 FOR UPDATE`,
        [other.id],
      );
      if (
        otherUserRes.rows.length > 0 ||
        (other.email !== null && other.email !== current.email) ||
        other.kind === 'faculty'
      ) {
        throw new ConflictError(
          'reg_no_already_claimed',
          'This registration number is already claimed by another person.',
        );
      }

      // Merge provisional person into unlinked historical person record:
      // Repoint user and delete provisional person first so uq_persons_email does not collide.
      await client.query(
        `UPDATE users
         SET person_id = $1, onboarding_complete = TRUE
         WHERE id = $2`,
        [other.id, userId],
      );

      await client.query(`DELETE FROM persons WHERE id = $1`, [current.person_id]);

      await client.query(
        `UPDATE persons
         SET full_name = $1,
             kind = 'alumni',
             email = $2,
             reg_no = $3,
             session = $4,
             company = COALESCE($5, company),
             job_role = COALESCE($6, job_role),
             location = COALESCE($7, location),
             domain = COALESCE($8, domain),
             open_to_mentor = COALESCE($9, open_to_mentor),
             bio = COALESCE($10, bio),
             skills = COALESCE($11, skills),
             links = COALESCE($12::jsonb, links),
             photo_url = COALESCE($13, photo_url)
         WHERE id = $14`,
        [
          data.fullName,
          current.email,
          validatedReg.regNo,
          validatedReg.session,
          data.company ?? null,
          data.jobRole ?? null,
          data.location ?? null,
          data.domain ?? null,
          data.openToMentor ?? null,
          data.bio ?? null,
          data.skills ?? null,
          data.links ? JSON.stringify(data.links) : null,
          data.photoUrl ?? null,
          other.id,
        ],
      );
      return;
    }

    await client.query(
      `UPDATE persons
       SET full_name = $1,
           reg_no = $2,
           session = $3,
           company = COALESCE($4, company),
           job_role = COALESCE($5, job_role),
           location = COALESCE($6, location),
           domain = COALESCE($7, domain),
           open_to_mentor = COALESCE($8, open_to_mentor),
           bio = COALESCE($9, bio),
           skills = COALESCE($10, skills),
           links = COALESCE($11::jsonb, links),
           photo_url = COALESCE($12, photo_url)
       WHERE id = $13`,
      [
        data.fullName,
        validatedReg.regNo,
        validatedReg.session,
        data.company ?? null,
        data.jobRole ?? null,
        data.location ?? null,
        data.domain ?? null,
        data.openToMentor ?? null,
        data.bio ?? null,
        data.skills ?? null,
        data.links ? JSON.stringify(data.links) : null,
        data.photoUrl ?? null,
        current.person_id,
      ],
    );
    await client.query(`UPDATE users SET onboarding_complete = TRUE WHERE id = $1`, [userId]);
  }, pool);

  const loaded = await loadSessionUser(pool, userId);
  return loaded.user;
}

export async function updateMe(
  pool: pg.Pool,
  userId: string,
  rawBody: unknown,
): Promise<SessionUser> {
  await withTransaction(async (client) => {
    const userRes = await client.query<{
      person_id: string;
      status: UserStatus;
      kind: PersonKind;
    }>(
      `SELECT u.person_id, u.status, p.kind
       FROM users u
       JOIN persons p ON p.id = u.person_id
       WHERE u.id = $1
       FOR UPDATE`,
      [userId],
    );

    const current = userRes.rows[0];
    if (!current) {
      throw new NotFoundError('user_not_found', 'User account not found.');
    }
    if (current.status !== 'active') {
      throw new ForbiddenError('account_not_active', 'Only active accounts can edit profile details.');
    }

    if (current.kind === 'student') {
      const data = parseKindScopedBody('student', studentPatchSchema, rawBody);
      await client.query(
        `UPDATE persons
         SET full_name = COALESCE($1, full_name),
             bio = COALESCE($2, bio),
             skills = COALESCE($3, skills),
             links = COALESCE($4::jsonb, links),
             photo_url = COALESCE($5, photo_url)
         WHERE id = $6`,
        [
          data.fullName ?? null,
          data.bio ?? null,
          data.skills ?? null,
          data.links ? JSON.stringify(data.links) : null,
          data.photoUrl ?? null,
          current.person_id,
        ],
      );
      return;
    }

    if (current.kind === 'faculty') {
      const data = parseKindScopedBody('faculty', facultyPatchSchema, rawBody);
      await client.query(
        `UPDATE persons
         SET full_name = COALESCE($1, full_name),
             designation = COALESCE($2, designation),
             bio = COALESCE($3, bio),
             skills = COALESCE($4, skills),
             links = COALESCE($5::jsonb, links),
             photo_url = COALESCE($6, photo_url)
         WHERE id = $7`,
        [
          data.fullName ?? null,
          data.designation ?? null,
          data.bio ?? null,
          data.skills ?? null,
          data.links ? JSON.stringify(data.links) : null,
          data.photoUrl ?? null,
          current.person_id,
        ],
      );
      return;
    }

    const data = parseKindScopedBody('alumni', alumniPatchSchema, rawBody);
    await client.query(
      `UPDATE persons
       SET full_name = COALESCE($1, full_name),
           company = COALESCE($2, company),
           job_role = COALESCE($3, job_role),
           location = COALESCE($4, location),
           domain = COALESCE($5, domain),
           open_to_mentor = COALESCE($6, open_to_mentor),
           bio = COALESCE($7, bio),
           skills = COALESCE($8, skills),
           links = COALESCE($9::jsonb, links),
           photo_url = COALESCE($10, photo_url)
       WHERE id = $11`,
      [
        data.fullName ?? null,
        data.company ?? null,
        data.jobRole ?? null,
        data.location ?? null,
        data.domain ?? null,
        data.openToMentor ?? null,
        data.bio ?? null,
        data.skills ?? null,
        data.links ? JSON.stringify(data.links) : null,
        data.photoUrl ?? null,
        current.person_id,
      ],
    );
  }, pool);

  const loaded = await loadSessionUser(pool, userId);
  return loaded.user;
}
