// Runs the Aegis daily jobs (joiners start, leavers lose access, access and trainings expire) by calling the API.
// Invoked by EventBridge Scheduler (event = {}) or by API Gateway (HTTP API, payload 2.0, IAM-authorised).
// No dependencies: Node 22 has fetch. A failure throws, so the scheduler retries and the error alarm fires.

const TIMEOUT_MS = 25_000;

export async function runDailyJobs({ baseUrl, adminUser, fetchImpl = fetch, log = console }) {
  if (!baseUrl) throw new Error('API_BASE_URL is not set');
  const url = `${baseUrl.replace(/\/$/, '')}/api/jobs/daily`;
  const started = Date.now();
  const response = await fetchImpl(url, {
    method: 'POST',
    headers: { 'X-Aegis-User': adminUser, Accept: 'application/json' },
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  const text = await response.text();
  let body;
  try { body = text ? JSON.parse(text) : null; } catch { body = { raw: text.slice(0, 500) }; }
  if (!response.ok) {
    // problem details from the API: keep the code and trace id in the log, they are what support needs
    log.error(JSON.stringify({ msg: 'daily jobs failed', status: response.status, code: body?.code, traceId: body?.traceId, detail: body?.detail }));
    throw new Error(`Aegis answered ${response.status}${body?.code ? ` (${body.code})` : ''}`);
  }
  log.info(JSON.stringify({ msg: 'daily jobs done', ms: Date.now() - started, report: body }));
  return body;
}

const isHttp = (event) => event?.requestContext?.http !== undefined;

export async function handler(event) {
  const via = isHttp(event) ? `api:${event.requestContext?.authorizer?.iam?.userArn ?? 'unknown'}` : 'schedule';
  console.info(JSON.stringify({ msg: 'starting', via }));
  try {
    const report = await runDailyJobs({ baseUrl: process.env.API_BASE_URL, adminUser: process.env.ADMIN_USER ?? 'E10007' });
    return isHttp(event) ? { statusCode: 200, headers: { 'content-type': 'application/json' }, body: JSON.stringify(report) } : report;
  } catch (error) {
    if (isHttp(event)) return { statusCode: 502, headers: { 'content-type': 'application/json' }, body: JSON.stringify({ error: error.message }) };
    throw error; // scheduler: retry, then the dead-letter queue
  }
}
