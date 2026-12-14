import './helpers/testEnv.js';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { isSafeHttpsUrl } from '../src/lib/validation.js';
import {
  createAdminUser,
  createTestAppContext,
  getStepUpToken,
  resetTestDatabase,
  setupTestDatabase,
  signupAndVerifyUser,
  teardownTestDatabase,
  type TestAppContext,
  type TestDbHandles,
} from './helpers/testDb.js';

const PASS = 'SUST_Swe!Challenger#2026';

describe('Gate 2 Challenger Regression Probes', () => {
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

  it('prevents outgoing GS from activating two different draft terms concurrently after losing primary admin in the first', async () => {
    const gs1 = await createAdminUser(ctx.app, db.adminPool, ctx.mailer, {
      email: '2020831001@student.sust.edu',
      password: PASS,
      fullName: 'Outgoing GS',
      isPrimaryAdmin: true,
    });
    const gs2 = await signupAndVerifyUser(ctx.app, ctx.mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'Incoming GS A',
    });
    const gs3 = await signupAndVerifyUser(ctx.app, ctx.mailer, {
      email: '2021831002@student.sust.edu',
      password: PASS,
      fullName: 'Incoming GS B',
    });

    const posRes = await request(ctx.app)
      .get('/api/v1/committee/positions')
      .set('Authorization', `Bearer ${gs1.accessToken}`);
    const gsPos = (posRes.body as Array<{ id: string; isGs: boolean }>).find((p) => p.isGs)!;

    const draft1 = await request(ctx.app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .send({ name: 'Concurrent Term A', session: '2026-27', status: 'draft' });
    const draft2 = await request(ctx.app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .send({ name: 'Concurrent Term B', session: '2027-28', status: 'draft' });

    await request(ctx.app)
      .put(`/api/v1/committee/terms/${draft1.body.id}/members`)
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .send({ members: [{ personId: gs2.user.personId, positionId: gsPos.id }] });
    await request(ctx.app)
      .put(`/api/v1/committee/terms/${draft2.body.id}/members`)
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .send({ members: [{ personId: gs3.user.personId, positionId: gsPos.id }] });

    const stepUp = await getStepUpToken(ctx.app, gs1.accessToken, PASS);

    const [resA, resB] = await Promise.all([
      request(ctx.app)
        .post(`/api/v1/committee/terms/${draft1.body.id}/activate`)
        .set('Authorization', `Bearer ${gs1.accessToken}`)
        .set('X-Step-Up', stepUp)
        .send({ gsPersonId: gs2.user.personId, keepOutgoingAsAdmin: false }),
      request(ctx.app)
        .post(`/api/v1/committee/terms/${draft2.body.id}/activate`)
        .set('Authorization', `Bearer ${gs1.accessToken}`)
        .set('X-Step-Up', stepUp)
        .send({ gsPersonId: gs3.user.personId, keepOutgoingAsAdmin: false }),
    ]);

    const successes = [resA, resB].filter((r) => r.status === 200);
    const rejections = [resA, resB].filter((r) => r.status === 403 || r.status === 409);

    expect(successes).toHaveLength(1);
    expect(rejections).toHaveLength(1);

    const transfersRes = await db.adminPool.query<{ cnt: number }>(
      `SELECT COUNT(*)::int AS cnt FROM authority_transfers`,
    );
    expect(transfersRes.rows[0]?.cnt).toBe(1);
  });

  it('does not leak plaintext concern trackingCode in Pino logs on GET /concerns/track/:code', async () => {
    const submitter = await signupAndVerifyUser(ctx.app, ctx.mailer, {
      email: '2023831077@student.sust.edu',
      password: PASS,
      fullName: 'Concern Submitter',
    });

    ctx.clearLogs();

    const submitRes = await request(ctx.app)
      .post('/api/v1/concerns')
      .set('Authorization', `Bearer ${submitter.accessToken}`)
      .send({
        route: 'society',
        category: 'Facilities',
        text: 'Lab chairs need maintenance in room 302.',
      });
    expect(submitRes.status).toBe(201);
    const trackingCode = submitRes.body.trackingCode as string;

    const trackRes = await request(ctx.app)
      .get(`/api/v1/concerns/track/${trackingCode}`)
      .set('Authorization', `Bearer ${submitter.accessToken}`);
    expect(trackRes.status).toBe(200);

    const rawLogsBlob = ctx.logLines.join('\n').toUpperCase();
    expect(rawLogsBlob).not.toContain(trackingCode.toUpperCase());
  });

  it('rejects IPv4-mapped IPv6 and trailing-dot localhost SSRF bypass URLs', async () => {
    const admin = await createAdminUser(ctx.app, db.adminPool, ctx.mailer, {
      email: '2020831002@student.sust.edu',
      password: PASS,
      fullName: 'Admin SSRF Check',
      isPrimaryAdmin: true,
    });

    const bypassUrls = [
      'https://localhost./admin',
      'https://foo.localhost./internal',
      'https://metadata.google.internal./computeMetadata/v1/',
      'https://[::ffff:127.0.0.1]/admin',
      'https://[::ffff:169.254.169.254]/latest/meta-data/',
      'https://[::ffff:7f00:1]/admin',
      'https://[::ffff:a9fe:a9fe]/latest/meta-data/',
    ];

    for (const url of bypassUrls) {
      expect(isSafeHttpsUrl(url)).toBe(false);
      const res = await request(ctx.app)
        .post('/api/v1/posts')
        .set('Authorization', `Bearer ${admin.accessToken}`)
        .send({ text: 'SSRF check post', linkUrl: url });
      expect(res.status).toBe(400);
    }
  });
});
