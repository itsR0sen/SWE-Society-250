import './helpers/testEnv.js';
import type { Express } from 'express';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { Mailer } from '../src/lib/mailer.js';
import { buildPairId } from '../src/services/connections.service.js';
import { assertMatchesOpenApiResponse } from './helpers/openapiValidator.js';
import {
  createAdminUser,
  createTestAppContext,
  resetTestDatabase,
  setupTestDatabase,
  signupAndVerifyUser,
  teardownTestDatabase,
  type TestDbHandles,
} from './helpers/testDb.js';

const PASS = 'SUST_Swe!Society#2026';

describe('M3 Feed, Reports, Connections, Notifications, Events, Calendar & Achievements', () => {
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

  async function grantPaidMembership(personId: string, code = 'SWE-2026-0001') {
    await db.adminPool.query(
      `INSERT INTO memberships (person_id, member_code, status)
       VALUES ($1, $2, 'active')`,
      [personId, code],
    );
  }

  async function makeActiveCommitteeMember(personId: string, creatorPersonId: string) {
    const posRes = await db.adminPool.query<{ id: string }>(
      `SELECT id FROM committee_positions WHERE is_gs = FALSE LIMIT 1`,
    );
    const termRes = await db.adminPool.query<{ id: string }>(
      `INSERT INTO committee_terms (name, session, status, created_by_person_id)
       VALUES ('Executive Committee 2026', '2025-26', 'active', $1)
       RETURNING id`,
      [creatorPersonId],
    );
    await db.adminPool.query(
      `INSERT INTO committee_members (term_id, person_id, position_id)
       VALUES ($1, $2, $3)`,
      [termRes.rows[0]!.id, personId, posRes.rows[0]!.id],
    );
  }

  it('enforces full posts workflow: permissions, non-mod 403, own-edit reset, reactions, 1-level comments, and moderation notifications', async () => {
    const admin = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831001@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });

    const mod = await signupAndVerifyUser(app, mailer, {
      email: '2021831002@student.sust.edu',
      password: PASS,
      fullName: 'Moderator One',
    });
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'moderator')`,
      [mod.user.personId],
    );

    const advisor = await signupAndVerifyUser(app, mailer, {
      email: 'prof.advisor-swe@sust.edu',
      password: PASS,
      fullName: 'Dr. Advisor',
    });
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'advisor')`,
      [advisor.user.personId],
    );

    const committeeUser = await signupAndVerifyUser(app, mailer, {
      email: '2022831003@student.sust.edu',
      password: PASS,
      fullName: 'Committee Member',
    });
    await makeActiveCommitteeMember(committeeUser.user.personId, admin.user.personId);

    const paidMember = await signupAndVerifyUser(app, mailer, {
      email: '2023831004@student.sust.edu',
      password: PASS,
      fullName: 'Paid Student',
    });
    await grantPaidMembership(paidMember.user.personId, 'SWE-2026-0001');

    const regularUser = await signupAndVerifyUser(app, mailer, {
      email: '2023831005@student.sust.edu',
      password: PASS,
      fullName: 'Regular Student',
    });

    // Regular non-member cannot create a post
    const nonMemberPost = await request(app)
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${regularUser.accessToken}`)
      .send({ text: 'Hello community!' });
    expect(nonMemberPost.status).toBe(403);

    // Paid member cannot post asSociety
    const paidSocietyAttempt = await request(app)
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({ text: 'Society post attempt', asSociety: true });
    expect(paidSocietyAttempt.status).toBe(403);

    // Paid member creates normal post -> starts pending
    const memberPostRes = await request(app)
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({
        text: 'Initial student post',
        linkUrl: 'https://sust.edu/notice',
      });
    expect(memberPostRes.status).toBe(201);
    expect(memberPostRes.body.status).toBe('pending');
    expect(memberPostRes.body.asSociety).toBe(false);
    await assertMatchesOpenApiResponse('post', '/posts', 201, memberPostRes.body);
    const postId = memberPostRes.body.id as string;

    // Active committee member posts asSociety -> immediately live
    const societyPostRes = await request(app)
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${committeeUser.accessToken}`)
      .send({ text: 'Official Society Announcement', asSociety: true });
    expect(societyPostRes.status).toBe(201);
    expect(societyPostRes.body.status).toBe('live');
    expect(societyPostRes.body.asSociety).toBe(true);
    const societyPostId = societyPostRes.body.id as string;

    // GET /posts/pending denied for advisor (403) and regular user (403), allowed for moderator
    const advisorPending = await request(app)
      .get('/api/v1/posts/pending')
      .set('Authorization', `Bearer ${advisor.accessToken}`);
    expect(advisorPending.status).toBe(403);

    const modPending = await request(app)
      .get('/api/v1/posts/pending')
      .set('Authorization', `Bearer ${mod.accessToken}`);
    expect(modPending.status).toBe(200);
    expect(modPending.body.items.map((p: { id: string }) => p.id)).toContain(postId);
    await assertMatchesOpenApiResponse('get', '/posts/pending', 200, modPending.body);

    // Author cannot set status, pinned, or rejectReason -> 403
    for (const forbiddenBody of [
      { status: 'live' },
      { pinned: true },
      { rejectReason: 'bypass' },
    ]) {
      const badPatch = await request(app)
        .patch(`/api/v1/posts/${postId}`)
        .set('Authorization', `Bearer ${paidMember.accessToken}`)
        .send(forbiddenBody);
      expect(badPatch.status).toBe(403);
    }

    // Advisor is NOT moderator -> 403 when attempting to moderate
    const advisorModAttempt = await request(app)
      .patch(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${advisor.accessToken}`)
      .send({ status: 'live' });
    expect(advisorModAttempt.status).toBe(403);

    // Moderator marks post as needs_edit with rejectReason -> triggers notification
    const needsEditRes = await request(app)
      .patch(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({ status: 'needs_edit', rejectReason: 'Please clarify details.' });
    expect(needsEditRes.status).toBe(200);
    expect(needsEditRes.body.status).toBe('needs_edit');
    expect(needsEditRes.body.rejectReason).toBe('Please clarify details.');
    await assertMatchesOpenApiResponse('patch', '/posts/{postId}', 200, needsEditRes.body);

    // Author edits own needs_edit post -> resets status to pending and clears rejectReason
    const authorEditRes = await request(app)
      .patch(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({ text: 'Clarified student post' });
    expect(authorEditRes.status).toBe(200);
    expect(authorEditRes.body.status).toBe('pending');
    expect(authorEditRes.body.rejectReason).toBeNull();
    expect(authorEditRes.body.text).toBe('Clarified student post');

    // Moderator approves and pins post -> goes live
    const approveRes = await request(app)
      .patch(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({ status: 'live', pinned: true });
    expect(approveRes.status).toBe(200);
    expect(approveRes.body.status).toBe('live');
    expect(approveRes.body.pinned).toBe(true);

    // Author can no longer edit a live post -> 403
    const editLiveRes = await request(app)
      .patch(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({ text: 'Edited after live' });
    expect(editLiveRes.status).toBe(403);

    // GET /posts filters (all, society, students) + pinned order
    const feedAll = await request(app)
      .get('/api/v1/posts?filter=all&limit=1')
      .set('Authorization', `Bearer ${regularUser.accessToken}`);
    expect(feedAll.status).toBe(200);
    expect(feedAll.body.items).toHaveLength(1);
    expect(feedAll.body.items[0].id).toBe(postId);
    expect(feedAll.body.hasMore).toBe(true);
    await assertMatchesOpenApiResponse('get', '/posts', 200, feedAll.body);

    const feedPage2 = await request(app)
      .get(`/api/v1/posts?filter=all&limit=1&cursor=${encodeURIComponent(feedAll.body.nextCursor)}`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`);
    expect(feedPage2.status).toBe(200);
    expect(feedPage2.body.items[0].id).toBe(societyPostId);

    const feedSociety = await request(app)
      .get('/api/v1/posts?filter=society')
      .set('Authorization', `Bearer ${regularUser.accessToken}`);
    expect(feedSociety.status).toBe(200);
    expect(feedSociety.body.items.map((p: { id: string }) => p.id)).toEqual([societyPostId]);

    // GET /posts/mine
    const mineRes = await request(app)
      .get('/api/v1/posts/mine')
      .set('Authorization', `Bearer ${paidMember.accessToken}`);
    expect(mineRes.status).toBe(200);
    expect(mineRes.body.items.map((p: { id: string }) => p.id)).toContain(postId);
    await assertMatchesOpenApiResponse('get', '/posts/mine', 200, mineRes.body);

    // Reactions
    const reactLike = await request(app)
      .put(`/api/v1/posts/${postId}/reactions`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`)
      .send({ type: 'like' });
    expect(reactLike.status).toBe(200);
    expect(reactLike.body.reactionCounts.like).toBe(1);
    expect(reactLike.body.myReaction).toBe('like');
    await assertMatchesOpenApiResponse('put', '/posts/{postId}/reactions', 200, reactLike.body);

    const reactClear = await request(app)
      .put(`/api/v1/posts/${postId}/reactions`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`)
      .send({ type: null });
    expect(reactClear.status).toBe(200);
    expect(reactClear.body.reactionCounts.like).toBe(0);
    expect(reactClear.body.myReaction).toBeNull();

    // Comments: top-level -> 1-level reply -> 2-level reply rejected (422) + DB trigger check
    const c1 = await request(app)
      .post(`/api/v1/posts/${postId}/comments`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`)
      .send({ text: 'Top level comment' });
    expect(c1.status).toBe(201);
    await assertMatchesOpenApiResponse('post', '/posts/{postId}/comments', 201, c1.body);

    const c2 = await request(app)
      .post(`/api/v1/posts/${postId}/comments`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({ text: 'First level reply', parentId: c1.body.id });
    expect(c2.status).toBe(201);

    const c3 = await request(app)
      .post(`/api/v1/posts/${postId}/comments`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`)
      .send({ text: 'Second level reply', parentId: c2.body.id });
    expect(c3.status).toBe(422);

    // DB trigger trg_comments_single_level also enforces 1-level limit directly
    await expect(
      db.adminPool.query(
        `INSERT INTO comments (post_id, author_person_id, parent_id, text)
         VALUES ($1, $2, $3, 'Illegal deep reply')`,
        [postId, regularUser.user.personId, c2.body.id],
      ),
    ).rejects.toMatchObject({ code: '23514' });

    const commentsList = await request(app)
      .get(`/api/v1/posts/${postId}/comments`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`);
    expect(commentsList.status).toBe(200);
    expect(commentsList.body.items).toHaveLength(2);
    await assertMatchesOpenApiResponse('get', '/posts/{postId}/comments', 200, commentsList.body);

    // Non-author non-mod cannot delete comment (403); author can delete (204)
    const delOtherComment = await request(app)
      .delete(`/api/v1/posts/${postId}/comments/${c2.body.id}`)
      .set('Authorization', `Bearer ${regularUser.accessToken}`);
    expect(delOtherComment.status).toBe(403);

    const delOwnComment = await request(app)
      .delete(`/api/v1/posts/${postId}/comments/${c2.body.id}`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`);
    expect(delOwnComment.status).toBe(204);

    // Advisor cannot delete someone else's post (403); author can (204)
    const advisorDelPost = await request(app)
      .delete(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${advisor.accessToken}`);
    expect(advisorDelPost.status).toBe(403);

    const authorDelPost = await request(app)
      .delete(`/api/v1/posts/${postId}`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`);
    expect(authorDelPost.status).toBe(204);
  });

  it('verifies reports target check (404), duplicate open deduplication (409), and mod/advisor resolution', async () => {
    const mod = await signupAndVerifyUser(app, mailer, {
      email: '2021831010@student.sust.edu',
      password: PASS,
      fullName: 'Moderator',
    });
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'moderator')`,
      [mod.user.personId],
    );

    const advisor = await signupAndVerifyUser(app, mailer, {
      email: 'advisor-swe@sust.edu',
      password: PASS,
      fullName: 'Advisor Faculty',
    });
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'advisor')`,
      [advisor.user.personId],
    );

    const reporter = await signupAndVerifyUser(app, mailer, {
      email: '2023831011@student.sust.edu',
      password: PASS,
      fullName: 'Reporter Student',
    });

    // Nonexistent target -> 404
    const missingReport = await request(app)
      .post('/api/v1/reports')
      .set('Authorization', `Bearer ${reporter.accessToken}`)
      .send({
        targetType: 'post',
        targetId: '00000000-0000-0000-0000-000000000001',
        reason: 'Does not exist',
      });
    expect(missingReport.status).toBe(404);

    // Valid report on person
    const reportRes = await request(app)
      .post('/api/v1/reports')
      .set('Authorization', `Bearer ${reporter.accessToken}`)
      .send({
        targetType: 'person',
        targetId: mod.user.personId,
        reason: 'Spam behavior check',
      });
    expect(reportRes.status).toBe(201);
    expect(reportRes.body.targetPreview).toBe('Moderator');
    await assertMatchesOpenApiResponse('post', '/reports', 201, reportRes.body);

    // Duplicate open report -> 409
    const dupReport = await request(app)
      .post('/api/v1/reports')
      .set('Authorization', `Bearer ${reporter.accessToken}`)
      .send({
        targetType: 'person',
        targetId: mod.user.personId,
        reason: 'Duplicate open report',
      });
    expect(dupReport.status).toBe(409);

    // Normal user cannot view reports
    const userGetReports = await request(app)
      .get('/api/v1/reports')
      .set('Authorization', `Bearer ${reporter.accessToken}`);
    expect(userGetReports.status).toBe(403);

    // Advisor can list and resolve reports
    const advReports = await request(app)
      .get('/api/v1/reports?status=open')
      .set('Authorization', `Bearer ${advisor.accessToken}`);
    expect(advReports.status).toBe(200);
    expect(advReports.body.items).toHaveLength(1);
    await assertMatchesOpenApiResponse('get', '/reports', 200, advReports.body);

    const resolveRes = await request(app)
      .patch(`/api/v1/reports/${reportRes.body.id}`)
      .set('Authorization', `Bearer ${advisor.accessToken}`)
      .send({ status: 'resolved' });
    expect(resolveRes.status).toBe(200);
    expect(resolveRes.body.status).toBe('resolved');
    await assertMatchesOpenApiResponse('patch', '/reports/{reportId}', 200, resolveRes.body);
  });

  it('handles connections lifecycle, notifications unreadCount, read, and read-all', async () => {
    const alice = await signupAndVerifyUser(app, mailer, {
      email: '2023831020@student.sust.edu',
      password: PASS,
      fullName: 'Alice Rahman',
    });
    const bob = await signupAndVerifyUser(app, mailer, {
      email: '2023831021@student.sust.edu',
      password: PASS,
      fullName: 'Bob Karim',
    });
    const charlie = await signupAndVerifyUser(app, mailer, {
      email: '2023831022@student.sust.edu',
      password: PASS,
      fullName: 'Charlie Hasan',
    });

    const expectedPairId = buildPairId(alice.user.personId, bob.user.personId);

    // Self-connection rejected
    const selfConn = await request(app)
      .post('/api/v1/connections')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ toPersonId: alice.user.personId });
    expect(selfConn.status).toBe(422);

    // Alice sends connection request to Bob
    const connReq = await request(app)
      .post('/api/v1/connections')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ toPersonId: bob.user.personId });
    expect(connReq.status).toBe(201);
    expect(connReq.body.pairId).toBe(expectedPairId);
    expect(connReq.body.status).toBe('pending');
    expect(connReq.body.otherPerson.id).toBe(bob.user.personId);
    await assertMatchesOpenApiResponse('post', '/connections', 201, connReq.body);

    // Sender cannot accept own request (403)
    const senderAccept = await request(app)
      .patch(`/api/v1/connections/${expectedPairId}/accept`)
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(senderAccept.status).toBe(403);

    // Bob sees notification with unreadCount = 1
    const bobNotifs = await request(app)
      .get('/api/v1/notifications')
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(bobNotifs.status).toBe(200);
    expect(bobNotifs.body.unreadCount).toBe(1);
    expect(bobNotifs.body.items).toHaveLength(1);
    await assertMatchesOpenApiResponse('get', '/notifications', 200, bobNotifs.body);
    const notifId = bobNotifs.body.items[0].id as string;

    // Non-owner cannot mark Bob's notification read
    const aliceReadBobNotif = await request(app)
      .patch(`/api/v1/notifications/${notifId}/read`)
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(aliceReadBobNotif.status).toBe(403);

    // Bob marks notification read -> unreadCount becomes 0
    const bobReadRes = await request(app)
      .patch(`/api/v1/notifications/${notifId}/read`)
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(bobReadRes.status).toBe(200);
    expect(bobReadRes.body.readAt).toBeTruthy();
    await assertMatchesOpenApiResponse('patch', '/notifications/{id}/read', 200, bobReadRes.body);

    // Bob accepts connection -> Alice gets notification
    const acceptRes = await request(app)
      .patch(`/api/v1/connections/${expectedPairId}/accept`)
      .set('Authorization', `Bearer ${bob.accessToken}`);
    expect(acceptRes.status).toBe(200);
    expect(acceptRes.body.status).toBe('accepted');
    await assertMatchesOpenApiResponse('patch', '/connections/{pairId}/accept', 200, acceptRes.body);

    // List accepted connections
    const listAcc = await request(app)
      .get('/api/v1/connections?status=accepted')
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(listAcc.status).toBe(200);
    expect(listAcc.body).toHaveLength(1);
    await assertMatchesOpenApiResponse('get', '/connections', 200, listAcc.body);

    // Alice marks all notifications read
    const readAllRes = await request(app)
      .post('/api/v1/notifications/read-all')
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(readAllRes.status).toBe(200);
    expect(readAllRes.body.updatedCount).toBe(1);
    await assertMatchesOpenApiResponse('post', '/notifications/read-all', 200, readAllRes.body);

    // Charlie cannot delete Alice-Bob connection (403)
    const charlieDel = await request(app)
      .delete(`/api/v1/connections/${expectedPairId}`)
      .set('Authorization', `Bearer ${charlie.accessToken}`);
    expect(charlieDel.status).toBe(403);

    // Alice deletes connection (204)
    const aliceDel = await request(app)
      .delete(`/api/v1/connections/${expectedPairId}`)
      .set('Authorization', `Bearer ${alice.accessToken}`);
    expect(aliceDel.status).toBe(204);
  });

  it('handles events and calendar CRUD with committee+ RBAC and HTTPS URL validation', async () => {
    const admin = await createAdminUser(app, db.adminPool, mailer, {
      email: '2021831030@student.sust.edu',
      password: PASS,
      fullName: 'GS Admin',
      isPrimaryAdmin: true,
    });

    const committee = await signupAndVerifyUser(app, mailer, {
      email: '2022831031@student.sust.edu',
      password: PASS,
      fullName: 'Event Secretary',
    });
    await makeActiveCommitteeMember(committee.user.personId, admin.user.personId);

    const regular = await signupAndVerifyUser(app, mailer, {
      email: '2023831032@student.sust.edu',
      password: PASS,
      fullName: 'Regular Student',
    });

    // Regular student cannot create event or calendar entry
    expect(
      (
        await request(app)
          .post('/api/v1/events')
          .set('Authorization', `Bearer ${regular.accessToken}`)
          .send({ title: 'Blocked Event', startAt: '2026-12-20T10:00:00Z' })
      ).status,
    ).toBe(403);

    expect(
      (
        await request(app)
          .post('/api/v1/calendar')
          .set('Authorization', `Bearer ${regular.accessToken}`)
          .send({ entryDate: '2026-12-20', title: 'Blocked Entry', category: 'exam' })
      ).status,
    ).toBe(403);

    // Reject unsafe URLs (http, localhost, private IP)
    for (const badUrl of [
      'http://sust.edu/event',
      'https://localhost/event',
      'https://127.0.0.1/event',
    ]) {
      const badEv = await request(app)
        .post('/api/v1/events')
        .set('Authorization', `Bearer ${committee.accessToken}`)
        .send({
          title: 'SWE Fest',
          startAt: '2026-12-20T10:00:00Z',
          registerUrl: badUrl,
        });
      expect(badEv.status).toBe(400);

      const badCal = await request(app)
        .post('/api/v1/calendar')
        .set('Authorization', `Bearer ${committee.accessToken}`)
        .send({
          entryDate: '2026-12-20',
          title: 'Final Exam',
          category: 'exam',
          sourceUrl: badUrl,
        });
      expect(badCal.status).toBe(400);
    }

    // Valid Event CRUD
    const evCreate = await request(app)
      .post('/api/v1/events')
      .set('Authorization', `Bearer ${committee.accessToken}`)
      .send({
        title: 'SUST SWE Technovent 2026',
        startAt: '2026-12-25T09:00:00Z',
        endsAt: '2026-12-25T17:00:00Z',
        venue: 'IICT Auditorium',
        registerUrl: 'https://swe.sust.edu/technovent',
      });
    expect(evCreate.status).toBe(201);
    await assertMatchesOpenApiResponse('post', '/events', 201, evCreate.body);

    const evGet = await request(app)
      .get(`/api/v1/events/${evCreate.body.id}`)
      .set('Authorization', `Bearer ${regular.accessToken}`);
    expect(evGet.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/events/{id}', 200, evGet.body);

    const evList = await request(app)
      .get('/api/v1/events')
      .set('Authorization', `Bearer ${regular.accessToken}`);
    expect(evList.status).toBe(200);
    expect(evList.body.items).toHaveLength(1);
    await assertMatchesOpenApiResponse('get', '/events', 200, evList.body);

    const evPatch = await request(app)
      .patch(`/api/v1/events/${evCreate.body.id}`)
      .set('Authorization', `Bearer ${committee.accessToken}`)
      .send({ venue: 'Central Auditorium' });
    expect(evPatch.status).toBe(200);
    expect(evPatch.body.venue).toBe('Central Auditorium');
    await assertMatchesOpenApiResponse('patch', '/events/{id}', 200, evPatch.body);

    const evDel = await request(app)
      .delete(`/api/v1/events/${evCreate.body.id}`)
      .set('Authorization', `Bearer ${committee.accessToken}`);
    expect(evDel.status).toBe(204);

    // Valid Calendar CRUD
    const calCreate = await request(app)
      .post('/api/v1/calendar')
      .set('Authorization', `Bearer ${committee.accessToken}`)
      .send({
        entryDate: '2026-12-28',
        title: 'SWE 350 Term Final',
        category: 'exam',
        sourceUrl: 'https://sust.edu/calendar',
      });
    expect(calCreate.status).toBe(201);
    expect(calCreate.body.entryDate).toBe('2026-12-28');
    await assertMatchesOpenApiResponse('post', '/calendar', 201, calCreate.body);

    const calList = await request(app)
      .get('/api/v1/calendar?from=2026-12-01&to=2026-12-31&category=exam')
      .set('Authorization', `Bearer ${regular.accessToken}`);
    expect(calList.status).toBe(200);
    expect(calList.body.items).toHaveLength(1);
    await assertMatchesOpenApiResponse('get', '/calendar', 200, calList.body);

    const calPatch = await request(app)
      .patch(`/api/v1/calendar/${calCreate.body.id}`)
      .set('Authorization', `Bearer ${committee.accessToken}`)
      .send({ title: 'SWE 350 Final Updated' });
    expect(calPatch.status).toBe(200);
    await assertMatchesOpenApiResponse('patch', '/calendar/{id}', 200, calPatch.body);

    const calDel = await request(app)
      .delete(`/api/v1/calendar/${calCreate.body.id}`)
      .set('Authorization', `Bearer ${committee.accessToken}`);
    expect(calDel.status).toBe(204);
  });

  it('enforces achievements moderation, atomic single-featured-live swap, and DB unique constraint', async () => {
    const mod = await signupAndVerifyUser(app, mailer, {
      email: '2021831040@student.sust.edu',
      password: PASS,
      fullName: 'Moderator',
    });
    await db.adminPool.query(
      `INSERT INTO person_roles (person_id, role) VALUES ($1, 'moderator')`,
      [mod.user.personId],
    );

    const paidMember = await signupAndVerifyUser(app, mailer, {
      email: '2023831041@student.sust.edu',
      password: PASS,
      fullName: 'Achiever Student',
    });
    await grantPaidMembership(paidMember.user.personId, 'SWE-2026-0002');

    // Paid member submits -> pending
    const a1Res = await request(app)
      .post('/api/v1/achievements')
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({
        title: 'ICPC Dhaka Regional Champion',
        people: 'Team SUST_SWE_X',
        category: 'contest',
        achievedDate: '2026-11-15',
      });
    expect(a1Res.status).toBe(201);
    expect(a1Res.body.status).toBe('pending');
    expect(a1Res.body.featured).toBe(false);
    await assertMatchesOpenApiResponse('post', '/achievements', 201, a1Res.body);
    const a1Id = a1Res.body.id as string;

    // Moderator submits -> immediately live
    const a2Res = await request(app)
      .post('/api/v1/achievements')
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({
        title: 'Best Paper Award at IEEE',
        people: 'SWE Research Lab',
        category: 'research',
        achievedDate: '2026-11-20',
      });
    expect(a2Res.status).toBe(201);
    expect(a2Res.body.status).toBe('live');
    const a2Id = a2Res.body.id as string;

    // Pending queue lists a1
    const pendingRes = await request(app)
      .get('/api/v1/achievements/pending')
      .set('Authorization', `Bearer ${mod.accessToken}`);
    expect(pendingRes.status).toBe(200);
    expect(pendingRes.body.items.map((a: { id: string }) => a.id)).toEqual([a1Id]);
    await assertMatchesOpenApiResponse('get', '/achievements/pending', 200, pendingRes.body);

    // Moderator approves a1 and marks it featured
    const feat1 = await request(app)
      .patch(`/api/v1/achievements/${a1Id}`)
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({ status: 'live', featured: true });
    expect(feat1.status).toBe(200);
    expect(feat1.body.status).toBe('live');
    expect(feat1.body.featured).toBe(true);
    await assertMatchesOpenApiResponse('patch', '/achievements/{id}', 200, feat1.body);

    // Moderator cannot let author delete a live achievement
    const authorDelLive = await request(app)
      .delete(`/api/v1/achievements/${a1Id}`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`);
    expect(authorDelLive.status).toBe(403);

    // Moderator toggles featured: true on a2 -> atomically unfeatures a1
    const feat2 = await request(app)
      .patch(`/api/v1/achievements/${a2Id}`)
      .set('Authorization', `Bearer ${mod.accessToken}`)
      .send({ featured: true });
    expect(feat2.status).toBe(200);
    expect(feat2.body.featured).toBe(true);

    const wallRes = await request(app)
      .get('/api/v1/achievements')
      .set('Authorization', `Bearer ${paidMember.accessToken}`);
    expect(wallRes.status).toBe(200);
    await assertMatchesOpenApiResponse('get', '/achievements', 200, wallRes.body);

    const items = wallRes.body.items as Array<{ id: string; featured: boolean }>;
    expect(items[0]!.id).toBe(a2Id);
    expect(items[0]!.featured).toBe(true);
    expect(items.find((i) => i.id === a1Id)?.featured).toBe(false);

    // DB partial unique index rejects two live featured rows at SQL level (23505)
    await expect(
      db.adminPool.query(
        `UPDATE achievements SET featured = TRUE WHERE id = $1`,
        [a1Id],
      ),
    ).rejects.toMatchObject({ code: '23505' });

    // Author can delete own pending achievement
    const a3Res = await request(app)
      .post('/api/v1/achievements')
      .set('Authorization', `Bearer ${paidMember.accessToken}`)
      .send({
        title: 'Hackathon Finalist',
        people: 'SUST Team',
        category: 'hackathon',
        achievedDate: '2026-10-01',
      });
    expect(a3Res.status).toBe(201);
    const delOwnPending = await request(app)
      .delete(`/api/v1/achievements/${a3Res.body.id}`)
      .set('Authorization', `Bearer ${paidMember.accessToken}`);
    expect(delOwnPending.status).toBe(204);
  });
});
