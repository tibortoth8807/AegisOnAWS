import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handler, runDailyJobs } from '../index.mjs';

const quiet = { info() {}, error() {} };
const respond = (status, body) => async (url, init) => {
  respond.last = { url, init };
  return new Response(typeof body === 'string' ? body : JSON.stringify(body), { status });
};

test('calls the jobs endpoint as the configured administrator', async () => {
  const report = await runDailyJobs({ baseUrl: 'https://d123.cloudfront.net/', adminUser: 'E10007', fetchImpl: respond(200, { started: 1, left: 0 }), log: quiet });
  assert.deepEqual(report, { started: 1, left: 0 });
  assert.equal(respond.last.url, 'https://d123.cloudfront.net/api/jobs/daily');
  assert.equal(respond.last.init.method, 'POST');
  assert.equal(respond.last.init.headers['X-Aegis-User'], 'E10007');
});

test('an error answer throws with the problem code, so the scheduler retries', async () => {
  const errors = [];
  await assert.rejects(
    runDailyJobs({ baseUrl: 'https://x', adminUser: 'E1', fetchImpl: respond(403, { code: 'forbidden', traceId: '00-abc' }), log: { info() {}, error: (m) => errors.push(m) } }),
    /403 \(forbidden\)/,
  );
  assert.match(errors[0], /"traceId":"00-abc"/);
});

test('a missing base URL is a configuration error', async () => {
  await assert.rejects(runDailyJobs({ baseUrl: '', adminUser: 'E1', fetchImpl: respond(200, {}), log: quiet }), /API_BASE_URL/);
});

test('through API Gateway the handler answers HTTP, also when the API fails', async () => {
  process.env.API_BASE_URL = 'https://x';
  const original = globalThis.fetch;
  try {
    globalThis.fetch = respond(500, 'boom');
    const event = { requestContext: { http: { method: 'POST' }, authorizer: { iam: { userArn: 'arn:aws:iam::1:user/ops' } } } };
    const answer = await handler(event);
    assert.equal(answer.statusCode, 502);
    globalThis.fetch = respond(200, { ok: true });
    assert.equal((await handler(event)).statusCode, 200);
    await assert.doesNotReject(handler({}));
  } finally {
    globalThis.fetch = original;
  }
});
