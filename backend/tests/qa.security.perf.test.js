import assert from 'node:assert/strict';
import http from 'node:http';
import jwt from 'jsonwebtoken';
import { createApp } from '../src/app.js';
import { pool, query } from '../src/db/pool.js';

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
  return { status: res.status, json, text, headers: res.headers };
}

async function run() {
  const app = createApp();
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    // 1. Security Headers (Helmet) & Rate Limiting Headers
    const health = await req(baseUrl, 'GET', '/api/health');
    assert.equal(health.status, 200);
    assert.equal(health.headers.get('x-content-type-options'), 'nosniff');
    assert.ok(health.headers.get('x-frame-options'));
    assert.ok(health.headers.get('x-request-id'));
    console.log('PASS [Security]: Helmet security headers & X-Request-Id present');

    // 2. SQL Injection resilience on Login & Track Complaint
    const sqliLogin = await req(baseUrl, 'POST', '/api/auth/login', {
      body: {
        email: "shahin.gs@student.sust.edu' OR '1'='1",
        password: "' OR '1'='1",
      },
    });
    assert.ok(sqliLogin.status === 400 || sqliLogin.status === 401);
    assert.ok(sqliLogin.headers.get('ratelimit-limit'));

    // Sign in with real seeded GS account
    const gsLogin = await req(baseUrl, 'POST', '/api/auth/login', {
      body: { email: 'shahin.gs@student.sust.edu', password: 'DemoPass123' },
    });
    assert.equal(gsLogin.status, 200);
    const gsToken = gsLogin.json.accessToken;

    const sqliTrack = await req(
      baseUrl,
      'GET',
      `/api/complaints/track/${encodeURIComponent("' OR '1'='1")}`,
      { token: gsToken },
    );
    assert.equal(sqliTrack.status, 404);
    console.log('PASS [Security]: Parameterized queries block SQL injection & rate limiter active');

    // 3. Forged / Tampered JWT rejected
    const forgedToken = jwt.sign({ sub: gsLogin.json.user.uid, role: 'advisor' }, 'wrong-secret');
    const forgedRes = await req(baseUrl, 'GET', '/api/users/me', { token: forgedToken });
    assert.equal(forgedRes.status, 401);
    console.log('PASS [Security]: Forged JWT signature rejected (401)');

    // 4. Password hash NEVER leaked in any API response
    const endpoints = ['/api/users/me', '/api/users', '/api/admin/users', '/api/posts'];
    for (const ep of endpoints) {
      const r = await req(baseUrl, 'GET', ep, { token: gsToken });
      assert.equal(r.status, 200, `Expected 200 on ${ep}`);
      assert.equal(r.text.includes('password_hash'), false, `password_hash leaked in ${ep}`);
      assert.equal(r.text.includes('$2a$'), false, `bcrypt hash leaked in ${ep}`);
      assert.equal(r.text.includes('$2b$'), false, `bcrypt hash leaked in ${ep}`);
    }
    console.log('PASS [Security]: Zero password hashes leaked across all API responses');

    // 5. Strict anonymity schema check on complaints table
    const cols = await query(
      `SELECT column_name FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = 'complaints'`,
    );
    const colNames = cols.rows.map((r) => r.column_name);
    for (const forbidden of ['uid', 'user_id', 'author_id', 'email', 'name', 'ip_address']) {
      assert.equal(colNames.includes(forbidden), false, `Forbidden identity column ${forbidden} in complaints`);
    }
    console.log('PASS [Security]: Complaints table has zero identity columns');

    // 6. Real seeded data persistence check across all modules
    const [posts, committee, events, calendar, achievements] = await Promise.all([
      req(baseUrl, 'GET', '/api/posts', { token: gsToken }),
      req(baseUrl, 'GET', '/api/committee', { token: gsToken }),
      req(baseUrl, 'GET', '/api/events', { token: gsToken }),
      req(baseUrl, 'GET', '/api/calendar', { token: gsToken }),
      req(baseUrl, 'GET', '/api/achievements', { token: gsToken }),
    ]);
    assert.ok(posts.json.posts.length >= 2);
    assert.ok(committee.json.committee.length >= 5);
    assert.ok(events.json.events.length >= 3);
    assert.ok(calendar.json.entries.length >= 4);
    assert.ok(achievements.json.achievements.length >= 3);
    console.log('PASS [Persistence]: All 5 core domain modules persisted and returned from PostgreSQL');

    // 7. Performance benchmark: 50 concurrent API requests
    const latencies = [];
    const startAll = process.hrtime.bigint();
    await Promise.all(
      Array.from({ length: 50 }, async () => {
        const t0 = process.hrtime.bigint();
        const r = await req(baseUrl, 'GET', '/api/posts', { token: gsToken });
        const ms = Number(process.hrtime.bigint() - t0) / 1e6;
        assert.equal(r.status, 200);
        latencies.push(ms);
      }),
    );
    const totalMs = Number(process.hrtime.bigint() - startAll) / 1e6;
    latencies.sort((a, b) => a - b);
    const p50 = latencies[Math.floor(latencies.length * 0.5)].toFixed(1);
    const p95 = latencies[Math.floor(latencies.length * 0.95)].toFixed(1);
    assert.ok(Number(p95) < 500, `p95 latency too high: ${p95}ms`);
    console.log(`PASS [Performance]: 50 concurrent GET /api/posts completed in ${totalMs.toFixed(1)}ms (p50=${p50}ms, p95=${p95}ms)`);

    console.log('\nALL QA SECURITY, PERSISTENCE & PERFORMANCE TESTS PASSED!');
  } finally {
    server.close();
    await pool.end();
  }
}

run().catch((err) => {
  console.error('QA security/perf test failed:', err);
  process.exit(1);
});
