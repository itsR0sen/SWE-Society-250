import assert from 'node:assert/strict';
import http from 'node:http';
import { createApp } from '../src/app.js';
import { pool, query } from '../src/db/pool.js';
import { generateOpaqueToken, sha256 } from '../src/services/crypto.js';

const TEST_STUDENT_EMAIL = 'test.student.auth@student.sust.edu';
const TEST_ADMIN_EMAIL = 'test.gs.auth@student.sust.edu';

async function cleanup() {
  await query('DELETE FROM users WHERE LOWER(email) IN ($1, $2)', [
    TEST_STUDENT_EMAIL,
    TEST_ADMIN_EMAIL,
  ]);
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
  return { status: res.status, json, text };
}

async function run() {
  await cleanup();
  const app = createApp();
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    // 1. Health check
    const health = await req(baseUrl, 'GET', '/api/health');
    assert.equal(health.status, 200);
    assert.equal(health.json.database, 'postgresql');
    console.log('PASS: Health check & PostgreSQL connection');

    // 2. Weak password rejected
    const weak = await req(baseUrl, 'POST', '/api/auth/register', {
      body: {
        name: 'Test Student',
        email: TEST_STUDENT_EMAIL,
        password: 'weak',
        type: 'student',
      },
    });
    assert.equal(weak.status, 400);
    assert.equal(weak.json.code, 'weak-password');
    console.log('PASS: Weak password validation');

    // 3. Register real test account
    const reg = await req(baseUrl, 'POST', '/api/auth/register', {
      body: {
        name: 'Test Student',
        email: TEST_STUDENT_EMAIL,
        password: 'Password123',
        type: 'student',
      },
    });
    assert.equal(reg.status, 201);
    assert.equal(reg.json.user.emailVerified, false);
    assert.ok(reg.json.accessToken);
    assert.ok(reg.json.refreshToken);

    // Confirm password is NOT stored in plaintext in Postgres
    const dbRow = await query(
      'SELECT password_hash FROM users WHERE LOWER(email) = $1',
      [TEST_STUDENT_EMAIL],
    );
    assert.notEqual(dbRow.rows[0].password_hash, 'Password123');
    assert.ok(dbRow.rows[0].password_hash.startsWith('$2'));
    console.log('PASS: User registration & bcrypt password hashing');

    // 4. Duplicate registration rejected
    const dup = await req(baseUrl, 'POST', '/api/auth/register', {
      body: {
        name: 'Test Student',
        email: TEST_STUDENT_EMAIL,
        password: 'Password123',
        type: 'student',
      },
    });
    assert.equal(dup.status, 409);
    console.log('PASS: Duplicate email rejection');

    // 5. Unverified user blocked from onboarding
    const blockedOnboard = await req(baseUrl, 'PUT', '/api/users/me/onboarding', {
      token: reg.json.accessToken,
      body: { regNo: '2022831001', session: '2022-23' },
    });
    assert.equal(blockedOnboard.status, 403);
    assert.equal(blockedOnboard.json.code, 'email-not-verified');
    console.log('PASS: Unverified email access gate');

    // 6. Email verification flow
    const rawVerifyToken = generateOpaqueToken(16);
    await query(
      `INSERT INTO email_verification_tokens (user_id, token_hash, expires_at)
       VALUES ($1, $2, NOW() + INTERVAL '1 hour')`,
      [reg.json.user.uid, sha256(rawVerifyToken)],
    );
    const verified = await req(baseUrl, 'POST', '/api/auth/verify-email', {
      body: { token: rawVerifyToken },
    });
    assert.equal(verified.status, 200);
    assert.equal(verified.json.user.emailVerified, true);
    console.log('PASS: Email verification');

    // 7. Onboarding & Profile management
    const onboarded = await req(baseUrl, 'PUT', '/api/users/me/onboarding', {
      token: reg.json.accessToken,
      body: { name: 'Test Student', regNo: '2022831001', session: '2022-23', type: 'student' },
    });
    assert.equal(onboarded.status, 200);
    assert.equal(onboarded.json.user.onboardingComplete, true);
    assert.equal(onboarded.json.user.approved, true);

    const updatedProfile = await req(baseUrl, 'PATCH', '/api/users/me', {
      token: reg.json.accessToken,
      body: { bio: 'SWE 250 student', skills: ['Flutter', 'Postgres'], role: 'gs' },
    });
    assert.equal(updatedProfile.status, 200);
    assert.equal(updatedProfile.json.user.bio, 'SWE 250 student');
    // Self role-escalation attempt must be ignored
    assert.equal(updatedProfile.json.user.role, 'user');
    console.log('PASS: Profile management & privilege escalation protection');

    // 8. RBAC check: student blocked from admin endpoint
    const studentAdmin = await req(baseUrl, 'GET', '/api/admin/users', {
      token: reg.json.accessToken,
    });
    assert.equal(studentAdmin.status, 403);

    // Promote a GS test account and verify admin access
    const gsReg = await req(baseUrl, 'POST', '/api/auth/register', {
      body: {
        name: 'Test GS',
        email: TEST_ADMIN_EMAIL,
        password: 'GsPassword123',
        type: 'student',
      },
    });
    await query(
      "UPDATE users SET email_verified = TRUE, approved = TRUE, role = 'gs' WHERE uid = $1",
      [gsReg.json.user.uid],
    );
    const gsLogin = await req(baseUrl, 'POST', '/api/auth/login', {
      body: { email: TEST_ADMIN_EMAIL, password: 'GsPassword123' },
    });
    const gsAdmin = await req(baseUrl, 'GET', '/api/admin/users', {
      token: gsLogin.json.accessToken,
    });
    assert.equal(gsAdmin.status, 200);

    const membership = await req(
      baseUrl,
      'PATCH',
      `/api/admin/users/${reg.json.user.uid}/membership`,
      { token: gsLogin.json.accessToken, body: { isMember: true } },
    );
    assert.equal(membership.status, 200);
    assert.equal(membership.json.user.isMember, true);
    assert.ok(membership.json.user.memberId.startsWith('SWE-'));
    console.log('PASS: Role-based access control & sequential Member ID');

    // 9. Refresh token rotation & logout revocation
    const rotated = await req(baseUrl, 'POST', '/api/auth/refresh', {
      body: { refreshToken: reg.json.refreshToken },
    });
    assert.equal(rotated.status, 200);
    assert.notEqual(rotated.json.refreshToken, reg.json.refreshToken);

    // Old refresh token must be rejected
    const replay = await req(baseUrl, 'POST', '/api/auth/refresh', {
      body: { refreshToken: reg.json.refreshToken },
    });
    assert.equal(replay.status, 401);

    // Logout revokes current refresh token
    const loggedOut = await req(baseUrl, 'POST', '/api/auth/logout', {
      body: { refreshToken: rotated.json.refreshToken },
    });
    assert.equal(loggedOut.status, 200);
    const afterLogout = await req(baseUrl, 'POST', '/api/auth/refresh', {
      body: { refreshToken: rotated.json.refreshToken },
    });
    assert.equal(afterLogout.status, 401);
    console.log('PASS: Refresh token rotation & logout revocation');

    // 10. Forgot password & reset password
    const forgot = await req(baseUrl, 'POST', '/api/auth/forgot-password', {
      body: { email: TEST_STUDENT_EMAIL },
    });
    assert.equal(forgot.status, 200);

    const resetCode = generateOpaqueToken(12);
    await query(
      `INSERT INTO password_reset_tokens (user_id, token_hash, expires_at)
       VALUES ($1, $2, NOW() + INTERVAL '1 hour')`,
      [reg.json.user.uid, sha256(resetCode)],
    );
    const resetRes = await req(baseUrl, 'POST', '/api/auth/reset-password', {
      body: { code: resetCode, newPassword: 'NewPassword456' },
    });
    assert.equal(resetRes.status, 200);

    const oldPassLogin = await req(baseUrl, 'POST', '/api/auth/login', {
      body: { email: TEST_STUDENT_EMAIL, password: 'Password123' },
    });
    assert.equal(oldPassLogin.status, 401);

    const newPassLogin = await req(baseUrl, 'POST', '/api/auth/login', {
      body: { email: TEST_STUDENT_EMAIL, password: 'NewPassword456' },
    });
    assert.equal(newPassLogin.status, 200);
    console.log('PASS: Forgot password & password reset');

    // 11. Change password with re-authentication
    const badChange = await req(baseUrl, 'POST', '/api/auth/change-password', {
      token: newPassLogin.json.accessToken,
      body: { currentPassword: 'WrongPassword1', newPassword: 'FinalPass789' },
    });
    assert.equal(badChange.status, 401);

    const goodChange = await req(baseUrl, 'POST', '/api/auth/change-password', {
      token: newPassLogin.json.accessToken,
      body: { currentPassword: 'NewPassword456', newPassword: 'FinalPass789' },
    });
    assert.equal(goodChange.status, 200);

    const finalLogin = await req(baseUrl, 'POST', '/api/auth/login', {
      body: { email: TEST_STUDENT_EMAIL, password: 'FinalPass789' },
    });
    assert.equal(finalLogin.status, 200);
    console.log('PASS: In-app change password with re-authentication');

    console.log('\nALL POSTGRESQL AUTH INTEGRATION TESTS PASSED!');
  } finally {
    await cleanup();
    server.close();
    await pool.end();
  }
}

run().catch((err) => {
  console.error('Integration test failed:', err);
  process.exit(1);
});
