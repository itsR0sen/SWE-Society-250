import './helpers/testEnv.js';
import type { Express } from 'express';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Mailer } from '../src/lib/mailer.js';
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

describe('Committee Lifecycle, Atomic GS Handover & Admin Role Guards', () => {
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

  it('creates archived historical committees with student & alumni without modifying roles or society_state', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'Current GS',
      isPrimaryAdmin: true,
    });

    const posRes = await request(app)
      .get('/api/v1/committee/positions')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    expect(posRes.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/committee/positions', 200, posRes.body);
    const gsPos = posRes.body.find((p: { isGs: boolean }) => p.isGs);
    const presPos = posRes.body.find((p: { slug: string }) => p.slug === 'president');

    // Reject creating directly as active with 422
    const rejectActive = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ name: 'Illegal Active', session: '2025-26', status: 'active' });
    expect(rejectActive.status).toBe(422);

    // Create historical archived committee
    const oldTermRes = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        name: 'Executive Committee 2020-21',
        session: '2020-21',
        status: 'archived',
        startsAt: '2020-01-01',
        endsAt: '2021-01-01',
      });
    expect(oldTermRes.status).toBe(201);
    await assertMatchesOpenApiResponse('post', '/committee/terms', 201, oldTermRes.body);
    expect(oldTermRes.body.status).toBe('archived');

    // Create unlinked alumni & student persons for historical roster
    const oldGsPerson = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ fullName: 'Old GS Alumni', kind: 'alumni', regNo: '2017831001' });
    const oldPresPerson = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ fullName: 'Old President Student', kind: 'student', regNo: '2017831002' });

    const rosterRes = await request(app)
      .put(`/api/v1/committee/terms/${oldTermRes.body.id}/members`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        members: [
          { personId: oldGsPerson.body.id, positionId: gsPos.id },
          { personId: oldPresPerson.body.id, positionId: presPos.id },
        ],
      });
    expect(rosterRes.status).toBe(200);
    expect(rosterRes.body.members).toHaveLength(2);

    // Verify society_state and person_roles were NOT touched
    const stateCheck = await db.adminPool.query<{
      primary_admin_person_id: string;
      active_committee_term_id: string | null;
    }>(`SELECT primary_admin_person_id, active_committee_term_id FROM society_state WHERE id = 1`);
    expect(stateCheck.rows[0]?.primary_admin_person_id).toBe(gs.user.personId);
    expect(stateCheck.rows[0]?.active_committee_term_id).toBeNull();

    const oldGsRoles = await db.adminPool.query(
      `SELECT role FROM person_roles WHERE person_id = $1`,
      [oldGsPerson.body.id],
    );
    expect(oldGsRoles.rows).toHaveLength(0);

    // GET /committee/active returns null when none active
    const activeRes = await request(app)
      .get('/api/v1/committee/active')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    expect(activeRes.status).toBe(200);
    expect(activeRes.body).toBeNull();
    await assertMatchesOpenApiResponse('get', '/committee/active', 200, activeRes.body);
  });

  it('rolls back activation with 422 gs_needs_account when incoming GS lacks verified active account', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'Current GS',
      isPrimaryAdmin: true,
    });
    const posRes = await request(app)
      .get('/api/v1/committee/positions')
      .set('Authorization', `Bearer ${gs.accessToken}`);
    const gsPos = posRes.body.find((p: { isGs: boolean }) => p.isGs);

    const draftRes = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ name: 'Draft EC 2026-27', session: '2026-27', status: 'draft' });

    // Pre-created person without a user account
    const unregPerson = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Unregistered GS',
        kind: 'student',
        email: '2023831077@student.sust.edu',
      });

    await request(app)
      .put(`/api/v1/committee/terms/${draftRes.body.id}/members`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        members: [{ personId: unregPerson.body.id, positionId: gsPos.id }],
      });

    const stepUp = await getStepUpToken(app, gs.accessToken, PASS);

    // Fails with 422 gs_needs_account
    const failAct = await request(app)
      .post(`/api/v1/committee/terms/${draftRes.body.id}/activate`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', stepUp)
      .send({ gsPersonId: unregPerson.body.id });
    expect(failAct.status).toBe(422);
    expect(failAct.body.code).toBe('gs_needs_account');

    // Verify rollback: term is still draft, society_state unchanged, no transfer logged
    const termCheck = await db.adminPool.query<{ status: string }>(
      `SELECT status FROM committee_terms WHERE id = $1`,
      [draftRes.body.id],
    );
    expect(termCheck.rows[0]?.status).toBe('draft');
    const transferCheck = await db.adminPool.query(`SELECT id FROM authority_transfers`);
    expect(transferCheck.rows).toHaveLength(0);
  });

  it('executes atomic GS handover (keepOutgoingAsAdmin=false default vs true, self-handover guard, token revocation, active GS protection)', async () => {
    const gs1 = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS One',
      isPrimaryAdmin: true,
    });
    const gs2 = await signupAndVerifyUser(app, mailer, {
      email: '2022831002@student.sust.edu',
      password: PASS,
      fullName: 'GS Two',
    });
    const gs3 = await signupAndVerifyUser(app, mailer, {
      email: '2023831003@student.sust.edu',
      password: PASS,
      fullName: 'GS Three',
    });
    const vpMember = await signupAndVerifyUser(app, mailer, {
      email: '2022831010@student.sust.edu',
      password: PASS,
      fullName: 'VP Member',
    });

    const posRes = await request(app)
      .get('/api/v1/committee/positions')
      .set('Authorization', `Bearer ${gs1.accessToken}`);
    const gsPos = posRes.body.find((p: { isGs: boolean }) => p.isGs);
    const vpPos = posRes.body.find((p: { slug: string }) => p.slug === 'vp');

    // Term 1 draft -> activate for gs1 (self-handover guard!)
    const term1Res = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .send({ name: 'EC 2025-26', session: '2025-26', status: 'draft' });
    await request(app)
      .put(`/api/v1/committee/terms/${term1Res.body.id}/members`)
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .send({ members: [{ personId: gs1.user.personId, positionId: gsPos.id }] });

    const stepUp1 = await getStepUpToken(app, gs1.accessToken, PASS);
    const selfAct = await request(app)
      .post(`/api/v1/committee/terms/${term1Res.body.id}/activate`)
      .set('Authorization', `Bearer ${gs1.accessToken}`)
      .set('X-Step-Up', stepUp1)
      .send({ gsPersonId: gs1.user.personId, keepOutgoingAsAdmin: false });
    expect(selfAct.status).toBe(200);
    await assertMatchesOpenApiResponse(
      'post',
      `/committee/terms/${term1Res.body.id}/activate`,
      200,
      selfAct.body,
    );

    // Self-handover preserved gs1's admin role! Re-login because token_version bumped
    const gs1Login1 = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2021831001@student.sust.edu', password: PASS });
    expect(gs1Login1.status).toBe(200);
    expect(gs1Login1.body.user.roles).toContain('admin');
    expect(gs1Login1.body.user.isPrimaryAdmin).toBe(true);
    const gs1Token2 = gs1Login1.body.accessToken as string;

    // Active term GS protection: replacing active GS via PUT /members returns 409
    const replaceActiveGs = await request(app)
      .put(`/api/v1/committee/terms/${term1Res.body.id}/members`)
      .set('Authorization', `Bearer ${gs1Token2}`)
      .send({
        members: [{ personId: gs2.user.personId, positionId: gsPos.id }],
      });
    expect(replaceActiveGs.status).toBe(409);
    expect(replaceActiveGs.body.code).toBe('cannot_replace_active_gs_without_handover');

    // Editing non-GS slot on active term succeeds
    const addVpOnActive = await request(app)
      .put(`/api/v1/committee/terms/${term1Res.body.id}/members`)
      .set('Authorization', `Bearer ${gs1Token2}`)
      .send({
        members: [
          { personId: gs1.user.personId, positionId: gsPos.id },
          { personId: vpMember.user.personId, positionId: vpPos.id },
        ],
      });
    expect(addVpOnActive.status).toBe(200);

    // Term 2 draft -> handover from gs1 to gs2 with default keepOutgoingAsAdmin=false
    const term2Res = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs1Token2}`)
      .send({ name: 'EC 2026-27', session: '2026-27', status: 'draft' });
    await request(app)
      .put(`/api/v1/committee/terms/${term2Res.body.id}/members`)
      .set('Authorization', `Bearer ${gs1Token2}`)
      .send({ members: [{ personId: gs2.user.personId, positionId: gsPos.id }] });

    const stepUp2 = await getStepUpToken(app, gs1Token2, PASS);
    const handover1 = await request(app)
      .post(`/api/v1/committee/terms/${term2Res.body.id}/activate`)
      .set('Authorization', `Bearer ${gs1Token2}`)
      .set('X-Step-Up', stepUp2)
      .send({ gsPersonId: gs2.user.personId });
    expect(handover1.status).toBe(200);
    expect(handover1.body.keepOutgoingAsAdmin).toBe(false);
    expect(handover1.body.outgoingPersonId).toBe(gs1.user.personId);
    expect(handover1.body.primaryAdminPersonId).toBe(gs2.user.personId);

    // Old access & refresh tokens for both gs1 and gs2 are revoked
    const oldGs1Me = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${gs1Token2}`);
    expect(oldGs1Me.status).toBe(401);
    const oldGs2Me = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${gs2.accessToken}`);
    expect(oldGs2Me.status).toBe(401);
    const oldGs2Refresh = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: gs2.refreshToken });
    expect(oldGs2Refresh.status).toBe(401);

    // gs1 logs back in -> no longer admin or primaryAdmin; forbidden from admin routes
    const gs1After = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2021831001@student.sust.edu', password: PASS });
    expect(gs1After.body.user.roles).not.toContain('admin');
    expect(gs1After.body.user.isPrimaryAdmin).toBe(false);
    const gs1Forbidden = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs1After.body.accessToken}`)
      .send({ name: 'Unauthorized Term', session: '2027-28', status: 'draft' });
    expect(gs1Forbidden.status).toBe(403);

    // gs2 logs back in -> isPrimaryAdmin & admin, term1 is archived, term2 is active
    const gs2After = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2022831002@student.sust.edu', password: PASS });
    expect(gs2After.body.user.roles).toContain('admin');
    expect(gs2After.body.user.isPrimaryAdmin).toBe(true);
    const gs2Token2 = gs2After.body.accessToken as string;

    const term1Check = await db.adminPool.query<{ status: string }>(
      `SELECT status FROM committee_terms WHERE id = $1`,
      [term1Res.body.id],
    );
    expect(term1Check.rows[0]?.status).toBe('archived');

    // Verify authority_transfers, audit_log, notifications
    const transfers = await db.adminPool.query(
      `SELECT * FROM authority_transfers WHERE to_term_id = $1`,
      [term2Res.body.id],
    );
    expect(transfers.rows).toHaveLength(1);
    const auditRes = await db.adminPool.query(
      `SELECT * FROM audit_log WHERE action = 'gs.handover' AND target_id = $1`,
      [term2Res.body.id],
    );
    expect(auditRes.rows).toHaveLength(1);
    const notifRes = await db.adminPool.query(
      `SELECT recipient_person_id FROM notifications WHERE type = 'gs_handover' AND entity_id = $1`,
      [term2Res.body.id],
    );
    expect(notifRes.rows).toHaveLength(2);

    // Term 3 draft -> handover from gs2 to gs3 with keepOutgoingAsAdmin=true
    const term3Res = await request(app)
      .post('/api/v1/committee/terms')
      .set('Authorization', `Bearer ${gs2Token2}`)
      .send({ name: 'EC 2027-28', session: '2027-28', status: 'draft' });
    await request(app)
      .put(`/api/v1/committee/terms/${term3Res.body.id}/members`)
      .set('Authorization', `Bearer ${gs2Token2}`)
      .send({ members: [{ personId: gs3.user.personId, positionId: gsPos.id }] });

    const stepUp3 = await getStepUpToken(app, gs2Token2, PASS);
    const handover2 = await request(app)
      .post(`/api/v1/committee/terms/${term3Res.body.id}/activate`)
      .set('Authorization', `Bearer ${gs2Token2}`)
      .set('X-Step-Up', stepUp3)
      .send({ gsPersonId: gs3.user.personId, keepOutgoingAsAdmin: true });
    expect(handover2.status).toBe(200);
    expect(handover2.body.keepOutgoingAsAdmin).toBe(true);

    const gs2Kept = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2022831002@student.sust.edu', password: PASS });
    expect(gs2Kept.body.user.roles).toContain('admin');
    expect(gs2Kept.body.user.isPrimaryAdmin).toBe(false);

    const gs3Now = await request(app)
      .post('/api/v1/auth/login')
      .send({ email: '2023831003@student.sust.edu', password: PASS });
    expect(gs3Now.body.user.roles).toContain('admin');
    expect(gs3Now.body.user.isPrimaryAdmin).toBe(true);
    const gs3Token = gs3Now.body.accessToken as string;

    // DELETE /persons/:personId/roles/admin primary-admin guard
    const gs3StepUp = await getStepUpToken(app, gs3Token, PASS);
    const delPrimary = await request(app)
      .delete(`/api/v1/persons/${gs3.user.personId}/roles/admin`)
      .set('Authorization', `Bearer ${gs3Token}`)
      .set('X-Step-Up', gs3StepUp);
    expect(delPrimary.status).toBe(409);
    expect(delPrimary.body.code).toBe('cannot_remove_primary_admin');

    // Primary Admin can remove secondary admin gs2
    const delSecondary = await request(app)
      .delete(`/api/v1/persons/${gs2.user.personId}/roles/admin`)
      .set('Authorization', `Bearer ${gs3Token}`)
      .set('X-Step-Up', gs3StepUp);
    expect(delSecondary.status).toBe(200);
    expect(delSecondary.body.roles).not.toContain('admin');
  });

  it('enforces cannot_leave_zero_admins when primary_admin_person_id is null or edge state', async () => {
    const admin = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'Sole Admin',
      isPrimaryAdmin: true,
    });
    const otherAdmin = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831002@student.sust.edu',
      password: PASS,
      fullName: 'Other Admin',
      isPrimaryAdmin: false,
    });

    // Clear primary_admin_person_id and delete first admin's role in DB to test zero-admin guard directly
    await db.adminPool.query(`DELETE FROM person_roles WHERE person_id = $1`, [admin.user.personId]);
    await db.adminPool.query(`UPDATE society_state SET primary_admin_person_id = $1 WHERE id = 1`, [
      admin.user.personId,
    ]);
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'admin') ON CONFLICT DO NOTHING`,
      [admin.user.personId],
    );

    // Wait: remove admin role from admin (if primary_admin_person_id points to someone else) -> hits cannot_leave_zero_admins
    await db.adminPool.query(`DELETE FROM person_roles WHERE person_id = $1`, [
      otherAdmin.user.personId,
    ]);
    await db.adminPool.query(`UPDATE society_state SET primary_admin_person_id = $1 WHERE id = 1`, [
      otherAdmin.user.personId,
    ]);

    const stepUp = await getStepUpToken(app, otherAdmin.accessToken, PASS);
    const res = await request(app)
      .delete(`/api/v1/persons/${admin.user.personId}/roles/admin`)
      .set('Authorization', `Bearer ${otherAdmin.accessToken}`)
      .set('X-Step-Up', stepUp);
    expect(res.status).toBe(409);
    expect(res.body.code).toBe('cannot_leave_zero_admins');
  });
});
