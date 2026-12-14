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

describe('Persons, Signup Linking, CSV Import & Connection-Gated Links', () => {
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

  it('links admin-created persons (email only, regNo only, regNo + null email) on signup/onboarding and preserves roles', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });
    const stepUp = await getStepUpToken(app, gs.accessToken, PASS);

    // 1. Admin creates student with email only -> auto-derives regNo & session
    const pEmailOnly = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Student Email Only',
        kind: 'student',
        email: '2023831011@student.sust.edu',
      });
    expect(pEmailOnly.status).toBe(201);
    expect(pEmailOnly.body.regNo).toBe('2023831011');
    expect(pEmailOnly.body.session).toBe('2023-24');

    // Pre-grant moderator role before account exists
    const grantMod = await request(app)
      .post(`/api/v1/persons/${pEmailOnly.body.id}/roles`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ role: 'moderator' });
    expect(grantMod.status).toBe(200);
    expect(grantMod.body.roles).toContain('moderator');

    const s1 = await signupAndVerifyUser(app, mailer, {
      email: '2023831011@student.sust.edu',
      password: PASS,
      fullName: 'Student Email Only',
    });
    expect(s1.user.personId).toBe(pEmailOnly.body.id);
    expect(s1.user.roles).toContain('moderator');

    // 2. Admin creates student with regNo only (email IS NULL) -> links on student signup
    const pRegOnly = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Student RegNo Only',
        kind: 'student',
        regNo: '2022831022',
      });
    expect(pRegOnly.status).toBe(201);
    expect(pRegOnly.body.email).toBeNull();
    expect(pRegOnly.body.session).toBe('2022-23');

    const s2 = await signupAndVerifyUser(app, mailer, {
      email: '2022831022@student.sust.edu',
      password: PASS,
      fullName: 'Student RegNo Only',
    });
    expect(s2.user.personId).toBe(pRegOnly.body.id);
    expect(s2.user.email).toBe('2022831022@student.sust.edu');

    // 3. Admin creates historical person with regNo + email IS NULL -> alumni onboarding merge
    const pHistAlumni = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Historical Graduated Member',
        kind: 'alumni',
        regNo: '2018831033',
        company: 'Old Company',
      });
    expect(pHistAlumni.status).toBe(201);
    expect(pHistAlumni.body.email).toBeNull();
    expect(pHistAlumni.body.session).toBe('2018-19');

    // Pre-grant admin role to historical person using stepUp
    const grantHistAdmin = await request(app)
      .post(`/api/v1/persons/${pHistAlumni.body.id}/roles`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', stepUp)
      .send({ role: 'admin' });
    expect(grantHistAdmin.status).toBe(200);

    const alumniSession = await signupAndVerifyUser(app, mailer, {
      email: 'historical.grad@gmail.com',
      password: PASS,
      fullName: 'Historical Graduated Member',
      onboarding: {
        fullName: 'Historical Graduated Member',
        regNo: '2018831033',
        company: 'Tech Corp',
        jobRole: 'Staff Engineer',
      },
    });
    expect(alumniSession.user.personId).toBe(pHistAlumni.body.id);
    expect(alumniSession.user.roles).toContain('admin');
    expect(alumniSession.user.status).toBe('pending_approval');

    // 4. Kind mismatch on signup (admin created faculty email? wait: faculty vs student mismatch via DB or alumni email)
    const pStudentWithAlumniEmail = await db.adminPool.query<{ id: string }>(
      `INSERT INTO persons (full_name, kind, email) VALUES ('Mismatch', 'alumni', 'mismatch@student.sust.edu') RETURNING id`,
    );
    expect(pStudentWithAlumniEmail.rows.length).toBe(1);

    const pFacultyCreated = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Dr. Faculty',
        kind: 'faculty',
        email: 'dr.faculty-swe@sust.edu',
        designation: 'Professor',
      });
    expect(pFacultyCreated.status).toBe(201);
    expect(pFacultyCreated.body.deptCode).toBe('swe');

    // Signup with student email matching a person marked alumni via reg_no causes 422 person_kind_mismatch
    await db.adminPool.query(
      `INSERT INTO persons (full_name, kind, reg_no, session)
       VALUES ('Alumni Row', 'alumni', '2021831088', '2021-22')`,
    );
    const mismatchSignup = await request(app).post('/api/v1/auth/signup').send({
      email: '2021831088@student.sust.edu',
      password: PASS,
      fullName: 'Student Trying Alumni RegNo',
    });
    expect(mismatchSignup.status).toBe(422);
    expect(mismatchSignup.body.code).toBe('person_kind_mismatch');
  });

  it('enforces per-kind field rules on POST/PATCH /persons and advisor faculty guard', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });
    const stepUp = await getStepUpToken(app, gs.accessToken, PASS);

    // Faculty cannot have regNo or session
    const badFaculty = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Bad Faculty',
        kind: 'faculty',
        regNo: '2020831005',
      });
    expect(badFaculty.status).toBe(422);
    expect(badFaculty.body.code).toBe('invalid_fields_for_kind');

    // Student cannot have deptCode or designation
    const badStudent = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Bad Student',
        kind: 'student',
        designation: 'Lecturer',
      });
    expect(badStudent.status).toBe(422);
    expect(badStudent.body.code).toBe('invalid_fields_for_kind');

    // Alumni cannot have deptCode or designation
    const badAlumni = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Bad Alumni',
        kind: 'alumni',
        deptCode: 'swe',
      });
    expect(badAlumni.status).toBe(422);
    expect(badAlumni.body.code).toBe('invalid_fields_for_kind');

    // Non-faculty cannot receive advisor role
    const studentRes = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Regular Student',
        kind: 'student',
        regNo: '2023831050',
      });
    expect(studentRes.status).toBe(201);

    const badAdvisor = await request(app)
      .post(`/api/v1/persons/${studentRes.body.id}/roles`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', stepUp)
      .send({ role: 'advisor' });
    expect(badAdvisor.status).toBe(422);

    // Create faculty, grant advisor, then block changing kind away from faculty
    const facRes = await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Prof. Advisor',
        kind: 'faculty',
        email: 'advisor-iict@sust.edu',
        designation: 'Associate Professor',
      });
    expect(facRes.status).toBe(201);

    const grantAdvisor = await request(app)
      .post(`/api/v1/persons/${facRes.body.id}/roles`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', stepUp)
      .send({ role: 'advisor' });
    expect(grantAdvisor.status).toBe(200);
    expect(grantAdvisor.body.roles).toContain('advisor');

    const changeKindBlocked = await request(app)
      .patch(`/api/v1/persons/${facRes.body.id}`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ kind: 'alumni' });
    expect(changeKindBlocked.status).toBe(422);
    expect(changeKindBlocked.body.code).toBe('advisor_must_be_faculty');
  });

  it('handles CSV import ?dryRun=true (zero DB writes) and ?dryRun=false (JSON & text/csv)', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });

    // Existing DB student to test skip & kind conflict
    await request(app)
      .post('/api/v1/persons')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({
        fullName: 'Existing Student',
        kind: 'student',
        email: '2022831010@student.sust.edu',
      });

    const csv = [
      'full_name,kind,email,reg_no,session,dept_code,designation',
      'New Student,student,2023831020@student.sust.edu,,,,',
      'Existing Student,student,2022831010@student.sust.edu,,,,',
      'Conflict Alumni,alumni,,2022831010,,,',
      'Dup Student,student,2023831020@student.sust.edu,,,,',
      'Valid Faculty,faculty,prof.a-swe@sust.edu,,,swe,Professor',
      'Bad Faculty,faculty,prof.b-swe@sust.edu,2020831001,,swe,Lecturer',
    ].join('\n');

    // Dry run via JSON
    const dryRes = await request(app)
      .post('/api/v1/persons/import?dryRun=true')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ csv });
    expect(dryRes.status).toBe(200);
    expect(dryRes.body).toMatchObject({
      dryRun: true,
      totalRows: 6,
      validRows: 3,
      errorCount: 3,
      createdCount: 0,
      skippedCount: 1,
    });
    expect(Array.isArray(dryRes.body.errors)).toBe(true);
    expect(Array.isArray(dryRes.body.preview)).toBe(true);

    // Verify zero DB writes during dryRun=true
    const checkNotCreated = await db.adminPool.query(
      `SELECT id FROM persons WHERE email IN ('2023831020@student.sust.edu', 'prof.a-swe@sust.edu')`,
    );
    expect(checkNotCreated.rows.length).toBe(0);

    // Real import via text/csv
    const applyRes = await request(app)
      .post('/api/v1/persons/import?dryRun=false')
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('Content-Type', 'text/csv')
      .send(csv);
    expect(applyRes.status).toBe(200);
    expect(applyRes.body).toMatchObject({
      dryRun: false,
      totalRows: 6,
      validRows: 3,
      createdCount: 2,
      skippedCount: 1,
      errorCount: 3,
    });

    const checkCreated = await db.adminPool.query(
      `SELECT email, kind FROM persons WHERE email IN ('2023831020@student.sust.edu', 'prof.a-swe@sust.edu') ORDER BY email`,
    );
    expect(checkCreated.rows).toHaveLength(2);
  });

  it('enforces connection-gated social links and committee visibility on GET /directory/people/:personId', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });

    const alice = await signupAndVerifyUser(app, mailer, {
      email: '2023831001@student.sust.edu',
      password: PASS,
      fullName: 'Alice Student',
      onboarding: {
        fullName: 'Alice Student',
        links: { github: 'https://github.com/alice-swe' },
      },
    });
    const bob = await signupAndVerifyUser(app, mailer, {
      email: '2023831002@student.sust.edu',
      password: PASS,
      fullName: 'Bob Student',
      onboarding: {
        fullName: 'Bob Student',
        links: { linkedin: 'https://linkedin.com/in/bob-swe' },
      },
    });
    const carol = await signupAndVerifyUser(app, mailer, {
      email: '2023831003@student.sust.edu',
      password: PASS,
      fullName: 'Carol Committee',
      onboarding: {
        fullName: 'Carol Committee',
        links: { github: 'https://github.com/carol-swe' },
      },
    });

    // Self always sees own links
    const selfView = await request(app)
      .get(`/api/v1/directory/people/${alice.user.personId}`)
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(selfView.status).toBe(200);
    expect(selfView.body.links).toEqual({ github: 'https://github.com/alice-swe' });

    // Unconnected viewer sees {}
    const unconnectedView = await request(app)
      .get(`/api/v1/directory/people/${alice.user.personId}`)
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(unconnectedView.status).toBe(200);
    expect(unconnectedView.body.links).toEqual({});
    expect(unconnectedView.body.connectionStatus).toBeNull();

    // Pending connection still sees {}
    const connReq = await request(app)
      .post('/api/v1/connections')
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .send({ toPersonId: alice.user.personId });
    expect(connReq.status).toBe(201);
    const pairId = connReq.body.pairId as string;

    const pendingView = await request(app)
      .get(`/api/v1/directory/people/${alice.user.personId}`)
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(pendingView.status).toBe(200);
    expect(pendingView.body.links).toEqual({});
    expect(pendingView.body.connectionStatus).toBe('pending');

    // Accepted connection reveals links
    const acceptRes = await request(app)
      .patch(`/api/v1/connections/${pairId}/accept`)
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(acceptRes.status).toBe(200);

    const acceptedView = await request(app)
      .get(`/api/v1/directory/people/${alice.user.personId}`)
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(acceptedView.status).toBe(200);
    expect(acceptedView.body.links).toEqual({ github: 'https://github.com/alice-swe' });
    expect(acceptedView.body.connectionStatus).toBe('accepted');

    // Active committee member's links are visible to any active user without connection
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
          { personId: carol.user.personId, positionId: vpPos.id },
        ],
      });
    const stepUp = await getStepUpToken(app, gs.accessToken, PASS);
    const actRes = await request(app)
      .post(`/api/v1/committee/terms/${termRes.body.id}/activate`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .set('X-Step-Up', stepUp)
      .send({ gsPersonId: gs.user.personId, keepOutgoingAsAdmin: true });
    expect(actRes.status).toBe(200);

    const committeeView = await request(app)
      .get(`/api/v1/directory/people/${carol.user.personId}`)
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(committeeView.status).toBe(200);
    expect(committeeView.body.isCommitteeMember).toBe(true);
    expect(committeeView.body.links).toEqual({ github: 'https://github.com/carol-swe' });

    // Directory endpoints return paginated summaries matching OpenAPI
    const membersRes = await request(app)
      .get('/api/v1/directory/members')
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(membersRes.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/directory/members', 200, membersRes.body);
  });

  it('approves or suspends pending alumni and revokes tokens on rejection', async () => {
    const gs = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });

    const mod = await signupAndVerifyUser(app, mailer, {
      email: '2022831005@student.sust.edu',
      password: PASS,
      fullName: 'Moderator Student',
    });
    await request(app)
      .post(`/api/v1/persons/${mod.user.personId}/roles`)
      .set('Authorization', `Bearer ${gs.accessToken}`)
      .send({ role: 'moderator' });

    const alum1 = await signupAndVerifyUser(app, mailer, {
      email: 'alum1@gmail.com',
      password: PASS,
      fullName: 'Alumni One',
      onboarding: { fullName: 'Alumni One', regNo: '2018831001' },
    });
    const alum2 = await signupAndVerifyUser(app, mailer, {
      email: 'alum2@gmail.com',
      password: PASS,
      fullName: 'Alumni Two',
      onboarding: { fullName: 'Alumni Two', regNo: '2018831002' },
    });

    // Moderator approves alum1
    const approveRes = await request(app)
      .post(`/api/v1/persons/${alum1.user.personId}/approve`)
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({ approved: true });
    expect(approveRes.status).toBe(200);
    expect(approveRes.body.userStatus).toBe('active');

    // Alum1 now appears in /directory/alumni
    const alumDir = await request(app)
      .get('/api/v1/directory/alumni')
      .set('Authorization', `Bearer ${mod.accessToken}`);
    expect(alumDir.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/directory/alumni', 200, alumDir.body);
    expect(alumDir.body.items.map((p: { id: string }) => p.id)).toContain(alum1.user.personId);
    expect(alumDir.body.items.map((p: { id: string }) => p.id)).not.toContain(alum2.user.personId);

    // Moderator rejects alum2 -> suspended, token_version bumped & refresh revoked
    const rejectRes = await request(app)
      .post(`/api/v1/persons/${alum2.user.personId}/approve`)
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({ approved: false });
    expect(rejectRes.status).toBe(200);
    expect(rejectRes.body.userStatus).toBe('suspended');

    const alum2Me = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${alum2.accessToken}`);
    expect(alum2Me.status).toBe(401);
    expect(alum2Me.body.code).toBe('token_revoked');

    const alum2Refresh = await request(app)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: alum2.refreshToken });
    expect(alum2Refresh.status).toBe(401);
  });
});
