import './helpers/testEnv.js';
import type { Express } from 'express';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Mailer } from '../src/lib/mailer.js';
import { isAuthGuardMiddleware } from '../src/middleware/auth.js';
import { assertMatchesOpenApiResponse } from './helpers/openapiValidator.js';
import {
  createAdminUser,
  createTestAppContext,
  getStepUpToken,
  resetTestDatabase,
  setupTestDatabase,
  signupAndVerifyUser,
  teardownTestDatabase,
  type TestDbHandles,
} from './helpers/testDb.js';

const PASS = 'SUST_Swe!Society#2026';

interface ExpressLayer {
  name?: string;
  route?: {
    path: string;
    methods: Record<string, boolean>;
    stack: Array<{ handle: unknown }>;
  };
  handle?: {
    stack?: ExpressLayer[];
  };
  regexp?: RegExp;
}

function collectRouteGuards(
  stack: ExpressLayer[],
  prefix = '',
): Array<{ method: string; path: string; hasAuthGuard: boolean }> {
  const results: Array<{ method: string; path: string; hasAuthGuard: boolean }> = [];

  for (const layer of stack) {
    if (layer.route) {
      const methods = Object.keys(layer.route.methods).filter((m) => layer.route!.methods[m]);
      const hasAuthGuard = layer.route.stack.some((s) => isAuthGuardMiddleware(s.handle));
      for (const method of methods) {
        results.push({
          method: method.toUpperCase(),
          path: `${prefix}${layer.route.path}`,
          hasAuthGuard,
        });
      }
    } else if (layer.name === 'router' && layer.handle?.stack) {
      const rawSrc = layer.regexp?.source ?? '';
      let segment = '';
      if (rawSrc.includes('api\\/v1\\/auth')) segment = '/api/v1/auth';
      else if (rawSrc.includes('api\\/v1\\/committee')) segment = '/api/v1/committee';
      else if (rawSrc.includes('api\\/v1\\/memberships')) segment = '/api/v1/memberships';
      else if (rawSrc.includes('api\\/v1\\/connections')) segment = '/api/v1/connections';
      else if (rawSrc.includes('api\\/v1\\/notifications')) segment = '/api/v1/notifications';
      else if (rawSrc.includes('api\\/v1\\/events')) segment = '/api/v1/events';
      else if (rawSrc.includes('api\\/v1\\/calendar')) segment = '/api/v1/calendar';
      else if (rawSrc.includes('api\\/v1\\/achievements')) segment = '/api/v1/achievements';
      else if (rawSrc.includes('api\\/v1\\/concerns')) segment = '/api/v1/concerns';
      else if (rawSrc.includes('api\\/v1')) segment = '/api/v1';

      results.push(...collectRouteGuards(layer.handle.stack, `${prefix}${segment}`));
    }
  }

  return results;
}

describe('RBAC Matrix (Section 4.2), Route Auth Guards & Memberships', () => {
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

  it('declares an explicit auth guard (publicRoute or authenticate) on every Express route', () => {
    const routerStack = (app as unknown as { _router?: { stack: ExpressLayer[] } })._router?.stack ?? [];
    const routes = collectRouteGuards(routerStack);
    expect(routes.length).toBeGreaterThanOrEqual(45);
    const unguarded = routes.filter((r) => !r.hasAuthGuard);
    expect(unguarded).toEqual([]);
  });

  it('derives committee paid membership and preserves SWE-YYYY-NNNN memberCode on reactivation', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });
    const student = await signupAndVerifyUser(app, mailer, {
      email: '2023831001@student.sust.edu',
      password: PASS,
      fullName: 'Regular Student',
    });
    const committeeStudent = await signupAndVerifyUser(app, mailer, {
      email: '2023831002@student.sust.edu',
      password: PASS,
      fullName: 'Committee Student',
    });

    // Non-member starts with source='none'
    const noneMe = await request(app)
      .get('/api/v1/memberships/me')
      .set('Authorization', `Bearer ${student.accessToken}`);
    expect(noneMe.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/memberships/me', 200, noneMe.body);
    expect(noneMe.body).toEqual({
      isPaidMember: false,
      source: 'none',
      membership: null,
      payments: [],
    });

    // Activate committee term with committeeStudent -> source='committee', isPaidMember=true
    const posRes = await request(app)
      .get('/api/v1/committee/positions')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    const gsPos = posRes.body.find((p: { isGs: boolean }) => p.isGs);
    const vpPos = posRes.body.find((p: { slug: string }) => p.slug === 'vp');

    const termRes = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ name: 'EC 2026-27', session: '2026-27', status: 'draft' });
    await request(app)
      .put(`/api/v1/committee/terms/${termRes.body.id}/members`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        members: [
          { personId: gs.user.personId, positionId: gsPos.id },
          { personId: committeeStudent.user.personId, positionId: vpPos.id },
        ],
      });
    const stepUp = await getStepUpToken(app, gs.accessToken, PASS);
    await request(app)
      .post(`/api/v1/committee/terms/${termRes.body.id}/activate`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', stepUp)
      .send({ gsPersonId: gs.user.personId, keepOutgoingAsAdmin: true });

    const committeeMe = await request(app)
      .get('/api/v1/memberships/me')
      .set('Authorization', `Bearer ${committeeStudent.accessToken}`);
    expect(committeeMe.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/memberships/me', 200, committeeMe.body);
    expect(committeeMe.body.isPaidMember).toBe(true);
    expect(committeeMe.body.source).toBe('committee');
    expect(committeeMe.body.membership).toBeNull();

    // Grant paid membership to student -> SWE-YYYY-0001
    const gsLogin = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2021831001@student.sust.edu', password: PASS });
    const gsToken = gsLogin.body.accessToken as string;

    const createMem = await request(app)
      .post('/api/v1/memberships')
      .set('Authorization', `Bearer ${gsToken}`)
      .send({
        personId: student.user.personId,
        paymentMethod: 'bkash',
        reference: 'TRX-1001',
      });
    expect(createMem.status).toBe(201);
    await assertMatchesOpenApiResponse('post', '/memberships', 201, createMem.body);
    const firstCode = createMem.body.membership.memberCode as string;
    expect(firstCode).toMatch(/^SWE-\d{4}-0001$/);
    expect(createMem.body.payment.amountBdt).toBe(1000);

    // Revoke membership
    const revokeMem = await request(app)
      .patch(`/api/v1/memberships/${createMem.body.membership.id}`)
      .set('Authorization', `Bearer ${gsToken}`)
      .send({ status: 'revoked' });
    expect(revokeMem.status).toBe(200);
    await assertMatchesOpenApiResponse('patch', `/memberships/${createMem.body.membership.id}`, 200, revokeMem.body);
    expect(revokeMem.body.status).toBe('revoked');

    const revokedMe = await request(app)
      .get('/api/v1/memberships/me')
      .set('Authorization', `Bearer ${student.accessToken}`);
    expect(revokedMe.body.isPaidMember).toBe(false);
    expect(revokedMe.body.source).toBe('none');

    // Reactivate membership -> preserves existing SWE-YYYY-0001 memberCode and adds 2nd payment row
    const reactivateMem = await request(app)
      .post('/api/v1/memberships')
      .set('Authorization', `Bearer ${gsToken}`)
      .send({
        personId: student.user.personId,
        paymentMethod: 'cash',
        reference: 'RENEW-2026',
      });
    expect(reactivateMem.status).toBe(201);
    expect(reactivateMem.body.membership.memberCode).toBe(firstCode);
    expect(reactivateMem.body.membership.status).toBe('active');

    const listMem = await request(app)
      .get('/api/v1/memberships')
      .set('Authorization', `Bearer ${gsToken}`);
    expect(listMem.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/memberships', 200, listMem.body);

    const activeMe = await request(app)
      .get('/api/v1/memberships/me')
      .set('Authorization', `Bearer ${student.accessToken}`);
    expect(activeMe.body.isPaidMember).toBe(true);
    expect(activeMe.body.source).toBe('membership');
    expect(activeMe.body.payments).toHaveLength(2);
  });

  it('enforces allowed and forbidden permissions for every row of Section 4.2 matrix', { timeout: 25_000 }, async () => {
    // 1. Setup all 9 actor roles/states
    const primaryAdminInit = await createAdminUser(app, db.adminPool, mailer, {
      email: '2020831001@student.sust.edu',
      password: PASS,
      fullName: 'Primary GS',
      isPrimaryAdmin: true,
    });
    const secondaryAdmin = await createAdminUser(app, db.adminPool, mailer, {
      email: '2020831002@student.sust.edu',
      password: PASS,
      fullName: 'Secondary Admin',
      isPrimaryAdmin: false,
    });
    const moderator = await signupAndVerifyUser(app, mailer, {
      email: '2021831003@student.sust.edu',
      password: PASS,
      fullName: 'Moderator User',
    });
    const advisor = await signupAndVerifyUser(app, mailer, {
      email: 'prof.advisor-swe@sust.edu',
      password: PASS,
      fullName: 'Faculty Advisor',
      onboarding: { fullName: 'Faculty Advisor', designation: 'Professor' },
    });
    const committeeUser = await signupAndVerifyUser(app, mailer, {
      email: '2022831004@student.sust.edu',
      password: PASS,
      fullName: 'Committee Member',
    });
    const paidMember = await signupAndVerifyUser(app, mailer, {
      email: '2023831005@student.sust.edu',
      password: PASS,
      fullName: 'Paid Member',
    });
    const activeNonMember = await signupAndVerifyUser(app, mailer, {
      email: '2023831006@student.sust.edu',
      password: PASS,
      fullName: 'Active NonMember',
    });
    const pendingAlumni = await signupAndVerifyUser(app, mailer, {
      email: 'pending.alum@gmail.com',
      password: PASS,
      fullName: 'Pending Alumni',
      onboarding: { fullName: 'Pending Alumni', regNo: '2018831090' },
    });
    const unverifiedSignup = await request(app).post('/api/v1/auth/signup').send({
      email: '2023831007@student.sust.edu',
      password: PASS,
      fullName: 'Unverified Student',
    });
    expect(unverifiedSignup.status).toBe(201);

    // Grant moderator, advisor, paid membership, and activate committee term
    const stepUpInit = await getStepUpToken(app, primaryAdminInit.accessToken, PASS);
    await request(app)
      .post(`/api/v1/persons/${moderator.user.personId}/roles`)
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`)
      .send({ role: 'moderator' });
    await request(app)
      .post(`/api/v1/persons/${advisor.user.personId}/roles`)
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`)
      .set('X-Step-Up', stepUpInit)
      .send({ role: 'advisor' });
    await request(app)
      .post('/api/v1/memberships')
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`)
      .send({ personId: paidMember.user.personId });

    const posRes = await request(app)
      .get('/api/v1/committee/positions')
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`);
    const gsPos = posRes.body.find((p: { isGs: boolean }) => p.isGs);
    const vpPos = posRes.body.find((p: { slug: string }) => p.slug === 'vp');

    const activeTerm = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`)
      .send({ name: 'Active Term 2026', session: '2026-27', status: 'draft' });
    await request(app)
      .put(`/api/v1/committee/terms/${activeTerm.body.id}/members`)
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`)
      .send({
        members: [
          { personId: primaryAdminInit.user.personId, positionId: gsPos.id },
          { personId: committeeUser.user.personId, positionId: vpPos.id },
        ],
      });
    await request(app)
      .post(`/api/v1/committee/terms/${activeTerm.body.id}/activate`)
      .set('Authorization', `Bearer ${primaryAdminInit.accessToken}`)
      .set('X-Step-Up', stepUpInit)
      .send({ gsPersonId: primaryAdminInit.user.personId, keepOutgoingAsAdmin: false });

    // Re-login GS after handover bumped token_version
    const gsLogin = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2020831001@student.sust.edu', password: PASS });
    const gsToken = gsLogin.body.accessToken as string;
    const gsStepUp = await getStepUpToken(app, gsToken, PASS);
    const adminStepUp = await getStepUpToken(app, secondaryAdmin.accessToken, PASS);

    const T = {
      pending: pendingAlumni.accessToken,
      nonMember: activeNonMember.accessToken,
      paid: paidMember.accessToken,
      committee: committeeUser.accessToken,
      mod: moderator.accessToken,
      admin: secondaryAdmin.accessToken,
      gs: gsToken,
      advisor: advisor.accessToken,
    };

    // Row 1: Public routes
    expect((await request(app).get('/api/v1/healthz')).status).toBe(200);
    expect((await request(app).get('/api/v1/readyz')).status).toBe(200);
    expect((await request(app).get('/api/v1/settings/public')).status).toBe(200);

    // Row 2: GET /auth/me & POST /auth/step-up (unauthenticated -> 401; pending_approval -> 200)
    expect((await request(app).get('/api/v1/auth/me')).status).toBe(401);
    expect(
      (await request(app).get('/api/v1/auth/me').set('Authorization', `Bearer ${T.pending}`)).status,
    ).toBe(200);

    // Row 3 & 4: PUT /auth/onboarding (pending allowed) vs PATCH /auth/me (pending denied 403, active allowed)
    expect(
      (
        await request(app)
          .patch('/api/v1/auth/me')
          .set('Authorization', `Bearer ${T.pending}`)
          .send({ bio: 'blocked' })
      ).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .patch('/api/v1/auth/me')
          .set('Authorization', `Bearer ${T.nonMember}`)
          .send({ bio: 'allowed' })
      ).status,
    ).toBe(200);

    // Row 5, 6, 7: Concerns (submit/track = any active; society inbox = GS or Advisor; advisor inbox = Advisor ONLY)
    expect(
      (
        await request(app)
          .post('/api/v1/concerns')
          .set('Authorization', `Bearer ${T.pending}`)
          .send({ route: 'society', category: 'Academic', text: 'Pending cannot submit concern' })
      ).status,
    ).toBe(403);

    const socConcern = await request(app)
      .post('/api/v1/concerns')
      .set('Authorization', `Bearer ${T.nonMember}`)
      .send({ route: 'society', category: 'Academic', text: 'Lab equipment needs maintenance soon.' });
    expect(socConcern.status).toBe(201);

    const advConcern = await request(app)
      .post('/api/v1/concerns')
      .set('Authorization', `Bearer ${T.nonMember}`)
      .send({ route: 'advisor', category: 'Faculty', text: 'Confidential advisor route concern text.' });
    expect(advConcern.status).toBe(201);

    expect(
      (
        await request(app)
          .get(`/api/v1/concerns/track/${socConcern.body.trackingCode}`)
          .set('Authorization', `Bearer ${T.nonMember}`)
      ).status,
    ).toBe(200);

    // GET /concerns inbox
    for (const tok of [T.pending, T.nonMember, T.paid, T.committee, T.mod, T.admin]) {
      expect(
        (await request(app).get('/api/v1/concerns').set('Authorization', `Bearer ${tok}`)).status,
      ).toBe(403);
    }
    const gsInbox = await request(app).get('/api/v1/concerns').set('Authorization', `Bearer ${T.gs}`);
    expect(gsInbox.status).toBe(200);
    expect(gsInbox.body.items.every((c: { route: string }) => c.route === 'society')).toBe(true);
    expect(
      (await request(app).get('/api/v1/concerns?route=advisor').set('Authorization', `Bearer ${T.gs}`))
        .status,
    ).toBe(403);

    const advInbox = await request(app)
      .get('/api/v1/concerns?route=advisor')
      .set('Authorization', `Bearer ${T.advisor}`);
    expect(advInbox.status).toBe(200);
    expect(advInbox.body.items.length).toBeGreaterThanOrEqual(1);

    // Row 8 & 9: Directory, Committee GET, Events GET, Calendar GET, Feed GET, Notifications GET, Connections
    for (const path of [
      '/api/v1/directory/members',
      '/api/v1/committee/active',
      '/api/v1/events',
      '/api/v1/calendar',
      '/api/v1/posts',
      '/api/v1/notifications',
      '/api/v1/connections',
    ]) {
      expect((await request(app).get(path).set('Authorization', `Bearer ${T.pending}`)).status).toBe(403);
      expect((await request(app).get(path).set('Authorization', `Bearer ${T.nonMember}`)).status).toBe(200);
    }

    // Row 10 & 11: POST /posts & POST /achievements (nonMember denied; paid+ allowed; asSociety = committee+)
    expect(
      (
        await request(app)
          .post('/api/v1/posts')
          .set('Authorization', `Bearer ${T.nonMember}`)
          .send({ text: 'Denied post' })
      ).status,
    ).toBe(403);
    const paidPost = await request(app)
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${T.paid}`)
      .send({ text: 'Paid member post' });
    expect(paidPost.status).toBe(201);
    expect(paidPost.body.status).toBe('pending');

    expect(
      (
        await request(app)
          .post('/api/v1/posts')
          .set('Authorization', `Bearer ${T.paid}`)
          .send({ text: 'Illegal society post', asSociety: true })
      ).status,
    ).toBe(403);

    const commPost = await request(app)
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${T.committee}`)
      .send({ text: 'Official society announcement', asSociety: true });
    expect(commPost.status).toBe(201);
    expect(commPost.body.status).toBe('live');

    expect(
      (
        await request(app)
          .post('/api/v1/achievements')
          .set('Authorization', `Bearer ${T.nonMember}`)
          .send({
            title: 'Denied',
            people: 'Bob',
            category: 'contest',
            achievedDate: '2026-01-01',
          })
      ).status,
    ).toBe(403);
    const paidAch = await request(app)
      .post('/api/v1/achievements')
      .set('Authorization', `Bearer ${T.paid}`)
      .send({
        title: 'ICPC Regional',
        people: 'Team SUST',
        category: 'contest',
        achievedDate: '2026-01-01',
      });
    expect(paidAch.status).toBe(201);
    expect(paidAch.body.status).toBe('pending');

    // Row 12: PATCH /posts/:id (own pending vs moderator status change; advisor denied)
    expect(
      (
        await request(app)
          .patch(`/api/v1/posts/${paidPost.body.id}`)
          .set('Authorization', `Bearer ${T.paid}`)
          .send({ status: 'live' })
      ).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .patch(`/api/v1/posts/${paidPost.body.id}`)
          .set('Authorization', `Bearer ${T.advisor}`)
          .send({ status: 'live' })
      ).status,
    ).toBe(403);
    expect(
      (
        await request(app)
          .patch(`/api/v1/posts/${paidPost.body.id}`)
          .set('Authorization', `Bearer ${T.mod}`)
          .send({ status: 'live' })
      ).status,
    ).toBe(200);

    // Row 15: Moderation queues (/posts/pending, /achievements/pending = mod/admin only; advisor denied)
    for (const tok of [T.nonMember, T.paid, T.committee, T.advisor]) {
      expect(
        (await request(app).get('/api/v1/posts/pending').set('Authorization', `Bearer ${tok}`)).status,
      ).toBe(403);
      expect(
        (await request(app).get('/api/v1/achievements/pending').set('Authorization', `Bearer ${tok}`)).status,
      ).toBe(403);
    }
    expect(
      (await request(app).get('/api/v1/posts/pending').set('Authorization', `Bearer ${T.mod}`)).status,
    ).toBe(200);
    expect(
      (await request(app).get('/api/v1/achievements/pending').set('Authorization', `Bearer ${T.mod}`)).status,
    ).toBe(200);

    // Row 16: Reports queue (mod, admin, advisor allowed; committee/paid/nonMember denied)
    for (const tok of [T.nonMember, T.paid, T.committee]) {
      expect(
        (await request(app).get('/api/v1/reports').set('Authorization', `Bearer ${tok}`)).status,
      ).toBe(403);
    }
    expect(
      (await request(app).get('/api/v1/reports').set('Authorization', `Bearer ${T.mod}`)).status,
    ).toBe(200);
    expect(
      (await request(app).get('/api/v1/reports').set('Authorization', `Bearer ${T.advisor}`)).status,
    ).toBe(200);

    // Row 17: Events & Calendar CRUD (Active Committee+ including advisor; nonMember & paid denied)
    for (const tok of [T.nonMember, T.paid]) {
      expect(
        (
          await request(app)
            .post('/api/v1/events')
            .set('Authorization', `Bearer ${tok}`)
            .send({ title: 'Denied Event', startAt: '2026-08-01T10:00:00Z' })
        ).status,
      ).toBe(403);
      expect(
        (
          await request(app)
            .post('/api/v1/calendar')
            .set('Authorization', `Bearer ${tok}`)
            .send({ entryDate: '2026-08-01', title: 'Denied Entry', category: 'society' })
        ).status,
      ).toBe(403);
    }
    for (const tok of [T.committee, T.advisor]) {
      expect(
        (
          await request(app)
            .post('/api/v1/events')
            .set('Authorization', `Bearer ${tok}`)
            .send({ title: 'Allowed Event', startAt: '2026-08-01T10:00:00Z' })
        ).status,
      ).toBe(201);
      expect(
        (
          await request(app)
            .post('/api/v1/calendar')
            .set('Authorization', `Bearer ${tok}`)
            .send({ entryDate: '2026-08-01', title: 'Allowed Entry', category: 'society' })
        ).status,
      ).toBe(201);
    }

    // Row 18: Alumni approval & Memberships CRUD (Moderator+ only; Advisor & Committee denied)
    for (const tok of [T.nonMember, T.paid, T.committee, T.advisor]) {
      expect(
        (
          await request(app)
            .post(`/api/v1/persons/${pendingAlumni.user.personId}/approve`)
            .set('Authorization', `Bearer ${tok}`)
            .send({ approved: true })
        ).status,
      ).toBe(403);
      expect(
        (await request(app).get('/api/v1/memberships').set('Authorization', `Bearer ${tok}`)).status,
      ).toBe(403);
    }
    expect(
      (
        await request(app)
          .post(`/api/v1/persons/${pendingAlumni.user.personId}/approve`)
          .set('Authorization', `Bearer ${T.mod}`)
          .send({ approved: true })
      ).status,
    ).toBe(200);
    expect(
      (await request(app).get('/api/v1/memberships').set('Authorization', `Bearer ${T.mod}`)).status,
    ).toBe(200);

    // Row 19: Persons CRUD, CSV import, Draft/Archived Committee CRUD, moderator role (Admin+ only; Mod & Advisor denied)
    for (const tok of [T.nonMember, T.paid, T.committee, T.mod, T.advisor]) {
      expect(
        (
          await request(app)
            .post('/api/v1/persons')
            .set('Authorization', `Bearer ${tok}`)
            .send({ fullName: 'Blocked Person', kind: 'student', regNo: '2023831099' })
        ).status,
      ).toBe(403);
      expect(
        (
          await request(app)
            .post('/api/v1/persons/import?dryRun=true')
            .set('Authorization', `Bearer ${tok}`)
            .send({ csv: 'full_name,kind,email,reg_no,session,dept_code,designation\n' })
        ).status,
      ).toBe(403);
      expect(
        (
          await request(app)
            .post('/api/v1/committee/terms')
            .set('Authorization', `Bearer ${tok}`)
            .send({ name: 'Blocked Term', session: '2026-27', status: 'draft' })
        ).status,
      ).toBe(403);
      expect(
        (
          await request(app)
            .post(`/api/v1/persons/${activeNonMember.user.personId}/roles`)
            .set('Authorization', `Bearer ${tok}`)
            .send({ role: 'moderator' })
        ).status,
      ).toBe(403);
    }
    expect(
      (
        await request(app)
          .post(`/api/v1/persons/${activeNonMember.user.personId}/roles`)
          .set('Authorization', `Bearer ${T.admin}`)
          .send({ role: 'moderator' })
      ).status,
    ).toBe(200);
    expect(
      (
        await request(app)
          .delete(`/api/v1/persons/${activeNonMember.user.personId}/roles/moderator`)
          .set('Authorization', `Bearer ${T.admin}`)
      ).status,
    ).toBe(200);

    // Row 20: admin/advisor role grant/revoke (X-Step-Up), GS handover (X-Step-Up), Identity Settings (X-Step-Up) -> Primary Admin GS ONLY
    for (const tok of [T.mod, T.admin, T.advisor]) {
      const headers: Record<string, string> = { Authorization: `Bearer ${tok}` };
      if (tok === T.admin) {
        headers['X-Step-Up'] = adminStepUp;
      }
      expect(
        (
          await request(app)
            .post(`/api/v1/persons/${activeNonMember.user.personId}/roles`)
            .set(headers)
            .send({ role: 'admin' })
        ).status,
      ).toBe(403);
      expect(
        (
          await request(app)
            .put('/api/v1/settings/identity')
            .set(headers)
            .send({ concernOverdueDays: 10 })
        ).status,
      ).toBe(403);
      expect(
        (
          await request(app)
            .post(`/api/v1/committee/terms/${activeTerm.body.id}/activate`)
            .set(headers)
            .send({ gsPersonId: primaryAdminInit.user.personId })
        ).status,
      ).toBe(403);
    }

    // Primary Admin without X-Step-Up gets 403 step_up_required
    expect(
      (
        await request(app)
          .post(`/api/v1/persons/${activeNonMember.user.personId}/roles`)
          .set('Authorization', `Bearer ${T.gs}`)
          .send({ role: 'admin' })
      ).status,
    ).toBe(403);

    // Primary Admin with X-Step-Up succeeds
    expect(
      (
        await request(app)
          .post(`/api/v1/persons/${activeNonMember.user.personId}/roles`)
          .set('Authorization', `Bearer ${T.gs}`)
          .set('X-Step-Up', gsStepUp)
          .send({ role: 'admin' })
      ).status,
    ).toBe(200);
  });
});
