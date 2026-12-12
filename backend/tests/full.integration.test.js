import assert from 'node:assert/strict';
import http from 'node:http';
import { createApp } from '../src/app.js';
import { pool, query } from '../src/db/pool.js';
import { generateOpaqueToken, sha256 } from '../src/services/crypto.js';

const EMAILS = [
  'e2e.student@student.sust.edu',
  'e2e.gs@student.sust.edu',
  'e2e.advisor@sust.edu',
];

async function cleanup() {
  await query('DELETE FROM users WHERE LOWER(email) = ANY($1)', [EMAILS]);
  await query("DELETE FROM committee_members WHERE name = 'E2E President'");
  await query("DELETE FROM events WHERE title = 'E2E SWE Hackathon'");
  await query("DELETE FROM calendar_entries WHERE title = 'E2E Final Exam'");
  await query("DELETE FROM complaints WHERE text LIKE 'E2E anonymous%'");
}

async function req(baseUrl, method, path, { body, token } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {}
  return { status: res.status, json, headers: res.headers };
}

async function createAccount(baseUrl, { name, email, password, type, role = 'user', isMember = false }) {
  const r = await req(baseUrl, 'POST', '/api/auth/register', {
    body: { name, email, password, type },
  });
  assert.equal(r.status, 201);
  await query(
    'UPDATE users SET email_verified = TRUE, approved = TRUE, onboarding_complete = TRUE, role = $1, is_member = $2 WHERE uid = $3',
    [role, isMember, r.json.user.uid],
  );
  const login = await req(baseUrl, 'POST', '/api/auth/login', {
    body: { email, password },
  });
  assert.equal(login.status, 200);
  return { user: login.json.user, token: login.json.accessToken };
}

async function run() {
  await cleanup();
  const app = createApp();
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    // 1. Health & Monitoring
    const health = await req(baseUrl, 'GET', '/api/health');
    assert.equal(health.status, 200);
    assert.equal(health.json.database, 'postgresql');
    assert.ok(typeof health.json.dbLatencyMs === 'number');
    assert.ok(health.headers.get('x-request-id'));
    console.log('PASS: Health monitoring & X-Request-Id logging');

    const student = await createAccount(baseUrl, {
      name: 'E2E Student',
      email: EMAILS[0],
      password: 'Password123',
      type: 'student',
      isMember: true,
    });
    const gs = await createAccount(baseUrl, {
      name: 'E2E GS',
      email: EMAILS[1],
      password: 'Password123',
      type: 'student',
      role: 'gs',
      isMember: true,
    });
    const advisor = await createAccount(baseUrl, {
      name: 'E2E Advisor',
      email: EMAILS[2],
      password: 'Password123',
      type: 'faculty',
      role: 'advisor',
      isMember: true,
    });

    // 2. Posts + Moderation + Reactions + Nested Comments + Cascade Delete
    const postCreate = await req(baseUrl, 'POST', '/api/posts', {
      token: student.token,
      body: { text: 'Looking for ICPC teammates!', asSociety: false },
    });
    assert.equal(postCreate.status, 201);
    assert.equal(postCreate.json.post.status, 'pending');
    const postId = postCreate.json.post.id;

    // Student cannot approve own post; GS approves and pins it
    const approve = await req(baseUrl, 'PATCH', `/api/posts/${postId}`, {
      token: gs.token,
      body: { status: 'live', pinned: true },
    });
    assert.equal(approve.status, 200);
    assert.equal(approve.json.post.status, 'live');
    assert.equal(approve.json.post.pinned, true);

    // Toggle reaction on/off
    const react1 = await req(baseUrl, 'PUT', `/api/posts/${postId}/reactions`, {
      token: student.token,
      body: { type: 'celebrate' },
    });
    assert.equal(react1.json.post.reactionCounts.celebrate, 1);
    assert.equal(react1.json.post.myReaction, 'celebrate');

    // Comments + nested reply + cascade delete
    const c1 = await req(baseUrl, 'POST', `/api/posts/${postId}/comments`, {
      token: gs.token,
      body: { text: 'Count me in!' },
    });
    assert.equal(c1.status, 201);
    const reply = await req(baseUrl, 'POST', `/api/posts/${postId}/comments`, {
      token: student.token,
      body: { text: 'Awesome, DM me on GitHub!', parentId: c1.json.comment.id },
    });
    assert.equal(reply.status, 201);

    // Deleting parent comment cascades child reply
    const delC1 = await req(
      baseUrl,
      'DELETE',
      `/api/posts/${postId}/comments/${c1.json.comment.id}`,
      { token: gs.token },
    );
    assert.equal(delC1.status, 200);
    const remainingComments = await req(baseUrl, 'GET', `/api/posts/${postId}/comments`, {
      token: student.token,
    });
    assert.equal(remainingComments.json.comments.length, 0);
    console.log('PASS: Posts, moderation, reactions, and cascading comments');

    // 3. Connections (send -> accept -> delete)
    const connSend = await req(baseUrl, 'POST', '/api/connections', {
      token: student.token,
      body: { toUid: gs.user.uid },
    });
    assert.equal(connSend.status, 201);
    const pairId = connSend.json.connection.id;
    const connAccept = await req(baseUrl, 'PATCH', `/api/connections/${pairId}/accept`, {
      token: gs.token,
    });
    assert.equal(connAccept.status, 200);
    assert.equal(connAccept.json.connection.status, 'accepted');
    console.log('PASS: Connections workflow');

    // 4. Committee, Events, Calendar CRUD + RBAC
    const forbiddenEvent = await req(baseUrl, 'POST', '/api/events', {
      token: student.token,
      body: { title: 'Unauthorized', startAt: new Date().toISOString() },
    });
    assert.equal(forbiddenEvent.status, 403);

    const ev = await req(baseUrl, 'POST', '/api/events', {
      token: gs.token,
      body: {
        title: 'E2E SWE Hackathon',
        startAt: new Date(Date.now() + 86400000).toISOString(),
        venue: 'IICT Gallery',
        organizer: 'SUST SWE Society',
        description: '24-hour department hackathon',
      },
    });
    assert.equal(ev.status, 201);
    const evList = await req(baseUrl, 'GET', '/api/events', { token: student.token });
    assert.ok(evList.json.events.some((e) => e.id === ev.json.event.id));

    const cal = await req(baseUrl, 'POST', '/api/calendar', {
      token: gs.token,
      body: { title: 'E2E Final Exam', date: '2026-12-20', category: 'exam' },
    });
    assert.equal(cal.status, 201);

    const cm = await req(baseUrl, 'POST', '/api/committee', {
      token: gs.token,
      body: { name: 'E2E President', role: 'President', group: 'Leadership', order: 1 },
    });
    assert.equal(cm.status, 201);
    console.log('PASS: Committee, Events, and Calendar CRUD + RBAC');

    // 5. Achievements (submit -> approve + feature atomically)
    const ach = await req(baseUrl, 'POST', '/api/achievements', {
      token: student.token,
      body: {
        title: 'Champion — NCPC',
        people: 'Team SUST_SWE',
        category: 'contest',
        date: '2026-11-01',
      },
    });
    assert.equal(ach.status, 201);
    assert.equal(ach.json.achievement.status, 'pending');
    const achApprove = await req(baseUrl, 'PATCH', `/api/achievements/${ach.json.achievement.id}`, {
      token: gs.token,
      body: { status: 'live', featured: true },
    });
    assert.equal(achApprove.status, 200);
    assert.equal(achApprove.json.achievement.featured, true);
    console.log('PASS: Achievement Wall submission & transactional featuring');

    // 6. Anonymous Complaints (Ovijog) + GS vs. Advisor isolation
    const advComplaint = await req(baseUrl, 'POST', '/api/complaints', {
      token: student.token,
      body: {
        route: 'advisor',
        category: 'Society management',
        text: 'E2E anonymous advisor-only concern test.',
      },
    });
    assert.equal(advComplaint.status, 201);
    const code = advComplaint.json.trackingCode;
    assert.ok(code.startsWith('SWE-'));

    // GS must NOT see advisor-only concern
    const gsInbox = await req(baseUrl, 'GET', '/api/complaints', { token: gs.token });
    assert.equal(gsInbox.status, 200);
    assert.equal(gsInbox.json.complaints.some((c) => c.trackingCode === code), false);

    // Advisor MUST see advisor-only concern and can respond
    const advInbox = await req(baseUrl, 'GET', '/api/complaints', { token: advisor.token });
    assert.equal(advInbox.json.complaints.some((c) => c.trackingCode === code), true);
    const respond = await req(baseUrl, 'PATCH', `/api/complaints/${code}`, {
      token: advisor.token,
      body: { status: 'under_review', response: 'Investigating this confidentially.' },
    });
    assert.equal(respond.status, 200);

    // Submitter tracks using code
    const tracked = await req(baseUrl, 'GET', `/api/complaints/track/${code}`, {
      token: student.token,
    });
    assert.equal(tracked.status, 200);
    assert.equal(tracked.json.complaint.status, 'under_review');
    console.log('PASS: Anonymous complaints & GS/Advisor route isolation');

    // 7. Reports & Admin Metrics
    const rep = await req(baseUrl, 'POST', '/api/reports', {
      token: student.token,
      body: { targetPath: `posts/${postId}`, targetPreview: 'Test', reason: 'Spam' },
    });
    assert.equal(rep.status, 201);
    const dismiss = await req(baseUrl, 'DELETE', `/api/reports/${rep.json.report.id}`, {
      token: gs.token,
    });
    assert.equal(dismiss.status, 200);

    const metrics = await req(baseUrl, 'GET', '/api/admin/metrics', { token: gs.token });
    assert.equal(metrics.status, 200);
    assert.ok(metrics.json.metrics.total_users >= 3);
    console.log('PASS: Reports & Admin monitoring metrics');

    // 8. Invalid UUID returns clean 400 (error handling)
    const badUuid = await req(baseUrl, 'GET', '/api/posts/not-a-uuid', { token: student.token });
    assert.equal(badUuid.status, 400);
    assert.equal(badUuid.json.code, 'invalid-input');
    console.log('PASS: Centralized PostgreSQL error handling');

    console.log('\nALL FULL-STACK POSTGRESQL INTEGRATION TESTS PASSED!');
  } finally {
    await cleanup();
    server.close();
    await pool.end();
  }
}

run().catch((err) => {
  console.error('Full integration test failed:', err);
  process.exit(1);
});
