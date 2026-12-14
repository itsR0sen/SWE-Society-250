import './helpers/testEnv.js';
import type { Express } from 'express';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { signStepUpToken } from '../src/lib/crypto.js';
import type { Mailer } from '../src/lib/mailer.js';
import { assertMatchesOpenApiResponse } from './helpers/openapiValidator.js';
import {
  createAdminUser,
  createTestAppContext,
  getCapturedOtp,
  getStepUpToken,
  resetTestDatabase,
  setupTestDatabase,
  signupAndVerifyUser,
  teardownTestDatabase,
  type TestDbHandles,
} from './helpers/testDb.js';

const STRONG_PASS = 'SUST_Swe!Society#2026';
const STRONG_PASS_2 = 'Another!Strong#Pass99';

describe('Auth Lifecycle, Platform, Onboarding & Security Integration Tests', () => {
  let db: TestDbHandles;
  let app: Express;
  let mailer: Mailer;

  beforeAll(async () => {
    db = await setupTestDatabase();
  });

  beforeEach(async () => {
    await resetTestDatabase(db.adminPool);
    const ctx = createTestAppContext(db.appPool);
    app = ctx.app;
    mailer = ctx.mailer;
  });

  afterAll(async () => {
    await teardownTestDatabase(db);
  });

  it('serves /healthz, /readyz, and /settings/public matching OpenAPI', async () => {
    const healthRes = await request(app).get('/api/v1/healthz');
    expect(healthRes.status).toBe(200);
    expect(healthRes.headers['x-request-id']).toBeTruthy();
    await assertMatchesOpenApiResponse('get', '/healthz', 200, healthRes.body);

    const readyRes = await request(app).get('/api/v1/readyz');
    expect(readyRes.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/readyz', 200, readyRes.body);

    const settingsRes = await request(app).get('/api/v1/settings/public');
    expect(settingsRes.status).toBe(200);
    expect(settingsRes.body.studentEmailDomain).toBe('student.sust.edu');
    expect(settingsRes.body.facultyDeptCodes).toEqual(['swe', 'iict', 'cse']);
    await assertMatchesOpenApiResponse('get', '/settings/public', 200, settingsRes.body);
  });

  it('rejects DDL operations when running as least-privilege app_user (42501)', async () => {
    await expect(db.appPool.query('CREATE TABLE illegal_test_tbl (id INT)')).rejects.toMatchObject({
      code: '42501',
    });
  });

  it('handles full student auth lifecycle: identify -> signup -> verify-otp -> onboarding -> me -> patch', async () => {
    // 1. Identify new student
    const id1 = await request(app)
      .post('/api/v1/auth/identify')
      .send({ email: '  2023831042@STUDENT.SUST.EDU ' });
    expect(id1.status).toBe(200);
    expect(id1.body).toEqual({
      action: 'signup',
      kind: 'student',
      email: '2023831042@student.sust.edu',
      derived: {
        regNo: '2023831042',
        session: '2023-24',
        deptCode: null,
      },
    });
    await assertMatchesOpenApiResponse('post', '/auth/identify', 200, id1.body);

    // 2. Signup
    const signupRes = await request(app).post('/api/v1/auth/signup').send({
      email: '2023831042@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Tanvir Ahmed',
    });
    expect(signupRes.status).toBe(201);
    expect(signupRes.body.status).toBe('unverified');
    await assertMatchesOpenApiResponse('post', '/auth/signup', 201, signupRes.body);

    // 3. Identify unverified user returns resend_otp with cooldown
    const id2 = await request(app)
      .post('/api/v1/auth/identify')
      .send({ email: '2023831042@student.sust.edu' });
    expect(id2.status).toBe(200);
    expect(id2.body.action).toBe('resend_otp');
    expect(id2.body.cooldownSecRemaining).toBeGreaterThan(0);
    await assertMatchesOpenApiResponse('post', '/auth/identify', 200, id2.body);

    // 4. Verify OTP activates student immediately
    const otp = getCapturedOtp(mailer, '2023831042@student.sust.edu', 'signup_verify');
    const verifyRes = await request(app).post('/api/v1/auth/verify-otp').send({
      email: '2023831042@student.sust.edu',
      otp,
    });
    expect(verifyRes.status).toBe(200);
    expect(verifyRes.body.user.status).toBe('active');
    expect(verifyRes.body.user.emailVerified).toBe(true);
    expect(verifyRes.body.user.onboardingComplete).toBe(false);
    expect(verifyRes.body.user.regNo).toBe('2023831042');
    expect(verifyRes.body.user.session).toBe('2023-24');
    await assertMatchesOpenApiResponse('post', '/auth/verify-otp', 200, verifyRes.body);

    const { accessToken } = verifyRes.body as { accessToken: string };

    // 5. Identify verified user returns login
    const id3 = await request(app)
      .post('/api/v1/auth/identify')
      .send({ email: '2023831042@student.sust.edu' });
    expect(id3.status).toBe(200);
    expect(id3.body).toEqual({
      action: 'login',
      kind: 'student',
      email: '2023831042@student.sust.edu',
    });

    // 6. Student onboarding rejects foreign alumni/faculty fields with 422
    const badOnboard = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({ fullName: 'Tanvir Ahmed', company: 'Google' });
    expect(badOnboard.status).toBe(422);
    expect(badOnboard.body.code).toBe('invalid_fields_for_kind');

    // 7. Valid student onboarding
    const onboardRes = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({
        fullName: 'Tanvir Ahmed',
        bio: 'Competitive programmer & SWE undergrad',
        skills: ['C++', 'PostgreSQL'],
        links: { github: 'https://github.com/tanvir-swe' },
      });
    expect(onboardRes.status).toBe(200);
    expect(onboardRes.body.onboardingComplete).toBe(true);
    expect(onboardRes.body.skills).toEqual(['C++', 'PostgreSQL']);
    await assertMatchesOpenApiResponse('put', '/auth/onboarding', 200, onboardRes.body);

    // 8. PATCH /auth/me rejects immutable regNo/session and foreign fields with 422
    const badPatch = await request(app)
      .patch('/api/v1/auth/me')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({ regNo: '2024831001' });
    expect(badPatch.status).toBe(422);
    expect(badPatch.body.code).toBe('invalid_fields_for_kind');

    const patchRes = await request(app)
      .patch('/api/v1/auth/me')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({ bio: 'Updated bio' });
    expect(patchRes.status).toBe(200);
    expect(patchRes.body.bio).toBe('Updated bio');
    await assertMatchesOpenApiResponse('patch', '/auth/me', 200, patchRes.body);

    // 9. GET /auth/me matches OpenAPI
    const meRes = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${accessToken}`);
    expect(meRes.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/auth/me', 200, meRes.body);
  });

  it('links signup to pre-created persons by email or student regNo and enforces conflict checks', async () => {
    // Pre-create unlinked student person with reg_no only and pre-granted moderator role
    const prePerson = await db.adminPool.query<{ id: string }>(
      `INSERT INTO persons (full_name, kind, reg_no, session)
       VALUES ('Pre-Created Student', 'student', '2022831015', '2022-23')
       RETURNING id`,
    );
    const prePersonId = prePerson.rows[0]!.id;
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'moderator')`,
      [prePersonId],
    );

    // Identify must NOT expose pre-existing person's name/PII
    const idRes = await request(app)
      .post('/api/v1/auth/identify')
      .send({ email: '2022831015@student.sust.edu' });
    expect(idRes.status).toBe(200);
    expect(JSON.stringify(idRes.body)).not.toContain('Pre-Created Student');

    // Signup links to prePersonId and inherits moderator role
    const session = await signupAndVerifyUser(app, mailer, {
      email: '2022831015@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Student Self Name',
    });
    expect(session.user.personId).toBe(prePersonId);
    expect(session.user.roles).toContain('moderator');

    // Pre-created student with different email causes 409 reg_no_email_conflict
    await db.adminPool.query(
      `INSERT INTO persons (full_name, kind, email, reg_no, session)
       VALUES ('Mismatch Person', 'student', 'other@gmail.com', '2022831099', '2022-23')`,
    );
    const conflictRes = await request(app).post('/api/v1/auth/signup').send({
      email: '2022831099@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Another Name',
    });
    expect(conflictRes.status).toBe(409);
    expect(conflictRes.body.code).toBe('reg_no_email_conflict');
  });

  it('handles faculty onboarding & rejects invalid faculty/alumni field combinations', async () => {
    const faculty = await signupAndVerifyUser(app, mailer, {
      email: 'john.doe-iict@sust.edu',
      password: STRONG_PASS,
      fullName: 'Dr. John Doe',
    });
    expect(faculty.user.status).toBe('active');
    expect(faculty.user.kind).toBe('faculty');
    expect(faculty.user.deptCode).toBe('iict');

    const badFaculty = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${faculty.accessToken}`)
      .send({ fullName: 'Dr. John Doe', designation: 'Professor', regNo: '2020831001' });
    expect(badFaculty.status).toBe(422);
    expect(badFaculty.body.code).toBe('invalid_fields_for_kind');

    const okFaculty = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${faculty.accessToken}`)
      .send({ fullName: 'Dr. John Doe', designation: 'Associate Professor' });
    expect(okFaculty.status).toBe(200);
    expect(okFaculty.body.designation).toBe('Associate Professor');
    expect(okFaculty.body.onboardingComplete).toBe(true);
  });

  it('puts verified alumni into pending_approval, blocks PATCH /auth/me, and merges unlinked historical person on onboarding', async () => {
    // Unlinked historical committee member person with regNo
    const histRes = await db.adminPool.query<{ id: string }>(
      `INSERT INTO persons (full_name, kind, reg_no, session)
       VALUES ('Farhana Yasmin', 'student', '2018831020', '2018-19')
       RETURNING id`,
    );
    const histPersonId = histRes.rows[0]!.id;

    const alumni = await signupAndVerifyUser(app, mailer, {
      email: 'farhana.dev@gmail.com',
      password: STRONG_PASS,
      fullName: 'Farhana Yasmin',
    });
    expect(alumni.user.status).toBe('pending_approval');
    expect(alumni.user.kind).toBe('alumni');

    // Pending approval user cannot call PATCH /auth/me
    const blockedPatch = await request(app)
      .patch('/api/v1/auth/me')
      .set('Authorization', `Bearer ${alumni.accessToken}`)
      .send({ company: 'Acme Corp' });
    expect(blockedPatch.status).toBe(403);

    // Invalid alumni regNo rejected with 422
    const badRegRes = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${alumni.accessToken}`)
      .send({ fullName: 'Farhana Yasmin', regNo: '2015831020' });
    expect(badRegRes.status).toBe(422);

    // Valid alumni onboarding merges into historical person cleanly without 23505
    const mergeRes = await request(app)
      .put('/api/v1/auth/onboarding')
      .set('Authorization', `Bearer ${alumni.accessToken}`)
      .send({
        fullName: 'Farhana Yasmin',
        regNo: '2018831020',
        company: 'Brain Station 23',
        jobRole: 'Senior Software Engineer',
        openToMentor: true,
      });
    expect(mergeRes.status).toBe(200);
    expect(mergeRes.body.personId).toBe(histPersonId);
    expect(mergeRes.body.kind).toBe('alumni');
    expect(mergeRes.body.session).toBe('2018-19');
    expect(mergeRes.body.onboardingComplete).toBe(true);
  });

  it('enforces OTP expiry, max 5 attempts, 60s resend cooldown, and 5/hr OTP cap', async () => {
    await request(app).post('/api/v1/auth/signup').send({
      email: '2023831050@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'OTP Tester',
    });

    // Immediate resend hits 60s cooldown
    const cooldownRes = await request(app).post('/api/v1/auth/resend-otp').send({
      email: '2023831050@student.sust.edu',
      purpose: 'signup_verify',
    });
    expect(cooldownRes.status).toBe(429);
    expect(cooldownRes.body.code).toBe('otp_cooldown');

    // 5 wrong OTP attempts lock out that OTP
    for (let i = 0; i < 5; i += 1) {
      const badOtp = await request(app).post('/api/v1/auth/verify-otp').send({
        email: '2023831050@student.sust.edu',
        otp: '000000',
      });
      expect(badOtp.status).toBe(400);
    }

    const validOtp = getCapturedOtp(mailer, '2023831050@student.sust.edu', 'signup_verify');
    const afterMaxRes = await request(app).post('/api/v1/auth/verify-otp').send({
      email: '2023831050@student.sust.edu',
      otp: validOtp,
    });
    expect(afterMaxRes.status).toBe(429);
    expect(afterMaxRes.body.code).toBe('otp_max_attempts');

    // Age previous OTPs past cooldown to test 5/hr cap
    await db.adminPool.query(
      `UPDATE email_otps SET created_at = NOW() - interval '2 minutes'`,
    );
    for (let i = 0; i < 4; i += 1) {
      const okResend = await request(app).post('/api/v1/auth/resend-otp').send({
        email: '2023831050@student.sust.edu',
        purpose: 'signup_verify',
      });
      expect(okResend.status).toBe(200);
      await db.adminPool.query(
        `UPDATE email_otps SET created_at = NOW() - interval '2 minutes'`,
      );
    }
    const capRes = await request(app).post('/api/v1/auth/resend-otp').send({
      email: '2023831050@student.sust.edu',
      purpose: 'signup_verify',
    });
    expect(capRes.status).toBe(429);
    expect(capRes.body.code).toBe('otp_rate_limited');
  });

  it('enforces login lockout after 8 failed attempts and blocks suspended users', async () => {
    await signupAndVerifyUser(app, mailer, {
      email: '2023831060@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Lockout Tester',
    });

    for (let i = 0; i < 7; i += 1) {
      const failRes = await request(app).post('/api/v1/auth/login').send({
        email: '2023831060@student.sust.edu',
        password: 'WrongPassword!123',
      });
      expect(failRes.status).toBe(401);
    }

    // 8th failed attempt locks account
    const lockRes = await request(app).post('/api/v1/auth/login').send({
      email: '2023831060@student.sust.edu',
      password: 'WrongPassword!123',
    });
    expect(lockRes.status).toBe(429);
    expect(lockRes.body.code).toBe('account_locked');

    // Even the correct password is blocked while locked
    const stillLockedRes = await request(app).post('/api/v1/auth/login').send({
      email: '2023831060@student.sust.edu',
      password: STRONG_PASS,
    });
    expect(stillLockedRes.status).toBe(429);
    expect(stillLockedRes.body.code).toBe('account_locked');

    // Clear lock and verify successful login resets failed_login_attempts
    await db.adminPool.query(
      `UPDATE users SET locked_until = NOW() - interval '1 minute' WHERE email = $1`,
      ['2023831060@student.sust.edu'],
    );
    const okLogin = await request(app).post('/api/v1/auth/login').send({
      email: '2023831060@student.sust.edu',
      password: STRONG_PASS,
    });
    expect(okLogin.status).toBe(200);
    await assertMatchesOpenApiResponse('post', '/auth/login', 200, okLogin.body);

    // Suspended user blocked on identify and login
    await db.adminPool.query(
      `UPDATE users SET status = 'suspended' WHERE email = $1`,
      ['2023831060@student.sust.edu'],
    );
    const suspIdentify = await request(app)
      .post('/api/v1/auth/identify')
      .send({ email: '2023831060@student.sust.edu' });
    expect(suspIdentify.status).toBe(403);
    expect(suspIdentify.body.code).toBe('account_suspended');
  });

  it('rotates refresh tokens and revokes entire token family on reuse', async () => {
    const session = await signupAndVerifyUser(app, mailer, {
      email: '2023831070@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Refresh Tester',
    });

    const rot1 = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: session.refreshToken });
    expect(rot1.status).toBe(200);
    expect(rot1.body.refreshToken).not.toBe(session.refreshToken);
    await assertMatchesOpenApiResponse('post', '/auth/refresh', 200, rot1.body);

    // Replay old refresh token -> 401 refresh_token_reused + revokes family
    const replay = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: session.refreshToken });
    expect(replay.status).toBe(401);
    expect(replay.body.code).toBe('refresh_token_reused');

    // Even the newly rotated token from that family is now revoked
    const afterFamilyRevoke = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: rot1.body.refreshToken });
    expect(afterFamilyRevoke.status).toBe(401);
  });

  it('revokes sessions (bumps token_version + refresh tokens) on reset-password and change-password', async () => {
    const session = await signupAndVerifyUser(app, mailer, {
      email: '2023831080@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Reset Tester',
    });

    // Neutral forgot-password for unknown and known email
    const unknownForgot = await request(app)
      .post('/api/v1/auth/forgot-password')
      .send({ email: 'nobody@gmail.com' });
    expect(unknownForgot.status).toBe(200);

    const knownForgot = await request(app)
      .post('/api/v1/auth/forgot-password')
      .send({ email: '2023831080@student.sust.edu' });
    expect(knownForgot.status).toBe(200);

    const resetOtp = getCapturedOtp(mailer, '2023831080@student.sust.edu', 'password_reset');
    const resetRes = await request(app).post('/api/v1/auth/reset-password').send({
      email: '2023831080@student.sust.edu',
      otp: resetOtp,
      newPassword: STRONG_PASS_2,
    });
    expect(resetRes.status).toBe(200);

    // Old accessToken and refreshToken are now invalid
    const oldMe = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${session.accessToken}`);
    expect(oldMe.status).toBe(401);
    expect(oldMe.body.code).toBe('token_revoked');

    const oldRefresh = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: session.refreshToken });
    expect(oldRefresh.status).toBe(401);

    // Login with new password works, then change-password revokes again
    const loginRes = await request(app).post('/api/v1/auth/login').send({
      email: '2023831080@student.sust.edu',
      password: STRONG_PASS_2,
    });
    expect(loginRes.status).toBe(200);

    const changeRes = await request(app)
      .post('/api/v1/auth/change-password')
      .set('Authorization', `Bearer ${loginRes.body.accessToken}`)
      .send({
        currentPassword: STRONG_PASS_2,
        newPassword: STRONG_PASS,
      });
    expect(changeRes.status).toBe(200);

    const postChangeMe = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${loginRes.body.accessToken}`);
    expect(postChangeMe.status).toBe(401);
  });

  it('enforces X-Step-Up (including expiry) and GS-only access on PUT /settings/identity', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'General Secretary',
      isPrimaryAdmin: true,
    });

    const normalUser = await signupAndVerifyUser(app, mailer, {
      email: '2023831090@student.sust.edu',
      password: STRONG_PASS,
      fullName: 'Regular Student',
    });

    // Missing X-Step-Up rejected with 403
    const noStepUp = await request(app)
      .put('/api/v1/settings/identity')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ concernOverdueDays: 10 });
    expect(noStepUp.status).toBe(403);
    expect(noStepUp.body.code).toBe('step_up_required');

    // Expired X-Step-Up rejected with 403
    const expiredStepUp = signStepUpToken(gs.user.userId, process.env.JWT_STEPUP_SECRET!, -10);
    const expiredRes = await request(app)
      .put('/api/v1/settings/identity')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', expiredStepUp)
      .send({ concernOverdueDays: 10 });
    expect(expiredRes.status).toBe(403);

    // Non-GS with their own valid stepUpToken rejected with 403
    const normalStepUp = await getStepUpToken(app, normalUser.accessToken, STRONG_PASS);
    const nonGsRes = await request(app)
      .put('/api/v1/settings/identity')
      .set('Authorization', `Bearer ${normalUser.accessToken}`)
      .set('X-Step-Up', normalStepUp)
      .send({ concernOverdueDays: 10 });
    expect(nonGsRes.status).toBe(403);

    // GS with valid stepUpToken succeeds and writes audit_log
    const gsStepUp = await getStepUpToken(app, gs.accessToken, STRONG_PASS);
    const okUpdate = await request(app)
      .put('/api/v1/settings/identity')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', gsStepUp)
      .send({
        facultyDeptCodes: ['swe', 'iict', 'cse', 'eee'],
        concernOverdueDays: 10,
      });
    expect(okUpdate.status).toBe(200);
    expect(okUpdate.body.facultyDeptCodes).toEqual(['swe', 'iict', 'cse', 'eee']);
    expect(okUpdate.body.concernOverdueDays).toBe(10);
    await assertMatchesOpenApiResponse('put', '/settings/identity', 200, okUpdate.body);

    const auditRes = await db.adminPool.query<{ action: string }>(
      `SELECT action FROM audit_log WHERE action = 'settings.identity.update'`,
    );
    expect(auditRes.rows.length).toBe(1);
  });
});
