import './helpers/testEnv.js';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { assertMatchesOpenApiResponse } from './helpers/openapiValidator.js';
import {
  createAdminUser,
  createTestAppContext,
  resetTestDatabase,
  setupTestDatabase,
  signupAndVerifyUser,
  teardownTestDatabase,
  type TestAppContext,
  type TestDbHandles,
} from './helpers/testDb.js';

const PASS = 'SUST_Swe!Society#2026';

describe('Ovijog Anonymous Concerns: Strict Anonymity, RBAC, Escalation & Overdue', () => {
  let db: TestDbHandles;
  let ctx: TestAppContext;

  beforeAll(async () => {
    db = await setupTestDatabase();
  });

  beforeEach(async () => {
    await resetTestDatabase(db.adminPool);
    ctx = createTestAppContext(db.appPool);
  });

  afterAll(async () => {
    await teardownTestDatabase(db);
  });

  it('guarantees zero PII in DB tables, Pino logs, and audit_log while enforcing GS/Advisor RBAC, escalation, and overdue calculation', async () => {
    const gs = await createAdminUser(ctx.app, db.adminPool, ctx.mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'Primary GS',
      isPrimaryAdmin: true,
    });

    const secondaryAdmin = await createAdminUser(ctx.app, db.adminPool, ctx.mailer, {
      email: '2021831002@student.sust.edu',
      password: PASS,
      fullName: 'Secondary Non-GS Admin',
      isPrimaryAdmin: false,
    });

    const advisor = await signupAndVerifyUser(ctx.app, ctx.mailer, {
      email: 'dr.advisor-swe@sust.edu',
      password: PASS,
      fullName: 'Dr. Faculty Advisor',
    });
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'advisor')`,
      [advisor.user.personId],
    );

    const submitter = await signupAndVerifyUser(ctx.app, ctx.mailer, {
      email: '2023831077@student.sust.edu',
      password: PASS,
      fullName: 'Anonymous Submitter SecretName',
    });

    // 1. Verify schema of concerns and concern_replies has ZERO identity/PII columns
    const colRes = await db.adminPool.query<{ table_name: string; column_name: string }>(
      `SELECT table_name, column_name
       FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name IN ('concerns', 'concern_replies')`,
    );
    const forbiddenColumns = new Set([
      'user_id',
      'person_id',
      'author_person_id',
      'submitted_by_person_id',
      'email',
      'ip',
      'ip_address',
      'user_agent',
      'tracking_code',
    ]);
    for (const row of colRes.rows) {
      expect(forbiddenColumns.has(row.column_name)).toBe(false);
    }

    // Clear logs and audit_log baseline before concerns traffic
    ctx.clearLogs();
    await db.adminPool.query(`DELETE FROM audit_log`);

    // 2. Submit a 'society' concern and an 'advisor' concern with identifying IP & UA headers
    const societyText = 'Lab PC monitors in IICT room 302 need urgent calibration.';
    const advisorText = 'Grading rubric transparency concern for SWE 350 lab project.';

    const submitSoc = await request(ctx.app)
      .post('/api/v1/concerns')
      .set('Authorization', `Bearer ${submitter.accessToken}`)
      .set('X-Forwarded-For', '203.0.113.77')
      .set('User-Agent', 'UniqueSubmitterPhone/9.9')
      .send({
        route: 'society',
        category: 'Lab Infrastructure',
        text: societyText,
      });
    expect(submitSoc.status).toBe(201);
    expect(submitSoc.body.trackingCode).toMatch(/^SWE-[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}-[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}$/);
    expect(submitSoc.body.status).toBe('submitted');
    await assertMatchesOpenApiResponse('post', '/concerns', 201, submitSoc.body);
    const socCode = submitSoc.body.trackingCode as string;

    const submitAdv = await request(ctx.app)
      .post('/api/v1/concerns')
      .set('Authorization', `Bearer ${submitter.accessToken}`)
      .set('X-Forwarded-For', '203.0.113.77')
      .set('User-Agent', 'UniqueSubmitterPhone/9.9')
      .send({
        route: 'advisor',
        category: 'Academic',
        text: advisorText,
      });
    expect(submitAdv.status).toBe(201);
    await assertMatchesOpenApiResponse('post', '/concerns', 201, submitAdv.body);
    const advCode = submitAdv.body.trackingCode as string;

    // 3. Track by code (including lowercase/whitespace tolerance) and 404 on unknown code
    const trackSoc = await request(ctx.app)
      .get(`/api/v1/concerns/track/${socCode.toLowerCase()}`)
      .set('Authorization', `Bearer ${submitter.accessToken}`)
      .set('X-Forwarded-For', '203.0.113.77')
      .set('User-Agent', 'UniqueSubmitterPhone/9.9');
    expect(trackSoc.status).toBe(200);
    expect(trackSoc.body.route).toBe('society');
    expect(trackSoc.body.isOverdue).toBe(false);
    expect(trackSoc.body.replies).toEqual([]);
    await assertMatchesOpenApiResponse('get', '/concerns/track/{code}', 200, trackSoc.body);

    const trackMissing = await request(ctx.app)
      .get('/api/v1/concerns/track/SWE-AAAA-BBBB')
      .set('Authorization', `Bearer ${submitter.accessToken}`);
    expect(trackMissing.status).toBe(404);

    // 4. Assert ZERO identity, IP, UA, req.body, or plaintext trackingCode in Pino logs!
    const parsedLogs = ctx.getParsedLogs();
    expect(parsedLogs.length).toBeGreaterThanOrEqual(4);
    const rawLogsBlob = ctx.logLines.join('\n');
    expect(rawLogsBlob).not.toContain(submitter.user.userId);
    expect(rawLogsBlob).not.toContain(submitter.user.personId);
    expect(rawLogsBlob).not.toContain(submitter.user.email);
    expect(rawLogsBlob).not.toContain('SecretName');
    expect(rawLogsBlob).not.toContain('203.0.113.77');
    expect(rawLogsBlob).not.toContain('UniqueSubmitterPhone');
    expect(rawLogsBlob).not.toContain(socCode);
    expect(rawLogsBlob).not.toContain(advCode);
    expect(rawLogsBlob).not.toContain(societyText);
    expect(rawLogsBlob).not.toContain(advisorText);
    for (const logObj of parsedLogs) {
      expect(logObj).not.toHaveProperty('userId');
      expect(logObj).not.toHaveProperty('personId');
      const reqObj = logObj.req as Record<string, unknown> | undefined;
      expect(reqObj).toBeDefined();
      expect(reqObj).not.toHaveProperty('body');
      expect(reqObj).not.toHaveProperty('headers');
      expect(reqObj).not.toHaveProperty('ip');
    }

    // 5. Assert plaintext trackingCode is NOT stored in concerns table
    const dbConcerns = await db.adminPool.query<{
      id: string;
      route: string;
      tracking_hash: string;
      tracking_hint: string;
      text: string;
    }>(`SELECT id, route, tracking_hash, tracking_hint, text FROM concerns`);
    expect(dbConcerns.rows).toHaveLength(2);
    const dbBlob = JSON.stringify(dbConcerns.rows);
    expect(dbBlob).not.toContain(socCode);
    expect(dbBlob).not.toContain(advCode);
    expect(dbBlob).not.toContain(submitter.user.userId);
    expect(dbBlob).not.toContain(submitter.user.personId);
    expect(dbBlob).not.toContain(submitter.user.email);

    const socConcernId = dbConcerns.rows.find((r) => r.route === 'society')!.id;
    const advConcernId = dbConcerns.rows.find((r) => r.route === 'advisor')!.id;

    // 6. RBAC: submitter and non-GS secondary admin are DENIED on GET/PATCH /concerns
    expect(
      (
        await request(ctx.app)
          .get('/api/v1/concerns')
          .set('Authorization', `Bearer ${submitter.accessToken}`)
      ).status,
    ).toBe(403);

    expect(
      (
        await request(ctx.app)
          .get('/api/v1/concerns')
          .set('Authorization', `Bearer ${secondaryAdmin.accessToken}`)
      ).status,
    ).toBe(403);

    expect(
      (
        await request(ctx.app)
          .patch(`/api/v1/concerns/${socConcernId}`)
          .set('Authorization', `Bearer ${secondaryAdmin.accessToken}`)
          .send({ status: 'under_review' })
      ).status,
    ).toBe(403);

    // 7. GS sees ONLY 'society' concerns and gets 403 on ?route=advisor or advisor concern PATCH
    const gsList = await request(ctx.app)
      .get('/api/v1/concerns')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    expect(gsList.status).toBe(200);
    expect(gsList.body.items).toHaveLength(1);
    expect(gsList.body.items[0].id).toBe(socConcernId);
    await assertMatchesOpenApiResponse('get', '/concerns', 200, gsList.body);

    const gsQueryAdv = await request(ctx.app)
      .get('/api/v1/concerns?route=advisor')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    expect(gsQueryAdv.status).toBe(403);

    const gsPatchAdv = await request(ctx.app)
      .patch(`/api/v1/concerns/${advConcernId}`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ status: 'under_review' });
    expect(gsPatchAdv.status).toBe(403);

    // 8. GS replies & escalates 'society' concern to 'advisor'
    const gsReply = await request(ctx.app)
      .patch(`/api/v1/concerns/${socConcernId}`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        status: 'under_review',
        replyMessage: 'We inspected Room 302 and are escalating to the Faculty Advisor.',
      });
    expect(gsReply.status).toBe(200);
    expect(gsReply.body.replies).toHaveLength(1);
    expect(gsReply.body.replies[0].handlerRoleLabel).toBe('General Secretary');
    await assertMatchesOpenApiResponse('patch', '/concerns/{id}', 200, gsReply.body);

    const gsEscalate = await request(ctx.app)
      .patch(`/api/v1/concerns/${socConcernId}`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ route: 'advisor' });
    expect(gsEscalate.status).toBe(200);
    expect(gsEscalate.body.route).toBe('advisor');
    expect(gsEscalate.body.status).toBe('escalated');
    expect(gsEscalate.body.escalatedAt).toBeTruthy();

    // After escalation, GS no longer sees it in their inbox
    const gsAfterEscalate = await request(ctx.app)
      .get('/api/v1/concerns')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    expect(gsAfterEscalate.status).toBe(200);
    expect(gsAfterEscalate.body.items).toHaveLength(0);

    // 9. Overdue calculation: age concern past app_settings.concern_overdue_days (7 days)
    await db.adminPool.query(
      `UPDATE concerns SET created_at = NOW() - interval '8 days' WHERE id = $1`,
      [socConcernId],
    );

    const trackOverdue = await request(ctx.app)
      .get(`/api/v1/concerns/track/${socCode}`)
      .set('Authorization', `Bearer ${submitter.accessToken}`);
    expect(trackOverdue.status).toBe(200);
    expect(trackOverdue.body.isOverdue).toBe(true);
    expect(trackOverdue.body.route).toBe('advisor');
    expect(trackOverdue.body.status).toBe('escalated');
    expect(trackOverdue.body.replies).toHaveLength(1);

    // 10. Advisor sees both concerns, replies as 'Faculty Advisor', and resolves
    const advInbox = await request(ctx.app)
      .get('/api/v1/concerns')
      .set('Authorization', `Bearer ${advisor.accessToken}`);
    expect(advInbox.status).toBe(200);
    expect(advInbox.body.items).toHaveLength(2);
    const overdueItem = advInbox.body.items.find((c: { id: string }) => c.id === socConcernId);
    expect(overdueItem.isOverdue).toBe(true);

    const advResolve = await request(ctx.app)
      .patch(`/api/v1/concerns/${socConcernId}`)
      .set('Authorization', `Bearer ${advisor.accessToken}`)
      .send({
        status: 'resolved',
        replyMessage: 'Replacement monitors approved by department.',
      });
    expect(advResolve.status).toBe(200);
    expect(advResolve.body.status).toBe('resolved');
    expect(advResolve.body.isOverdue).toBe(false);
    expect(advResolve.body.replies).toHaveLength(2);
    expect(advResolve.body.replies[1].handlerRoleLabel).toBe('Faculty Advisor');

    // 11. Verify ZERO rows written to audit_log by any concern operation
    const auditRes = await db.adminPool.query<{ count: number }>(
      `SELECT COUNT(*)::int AS count FROM audit_log`,
    );
    expect(auditRes.rows[0]!.count).toBe(0);
  });
});
