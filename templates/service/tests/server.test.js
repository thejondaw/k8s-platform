// node --test: built in, no dependencies
const { test, after } = require('node:test');
const assert = require('node:assert');
const { start } = require('../src/server');

const server = start(0);
const base = () => `http://127.0.0.1:${server.address().port}`;
after(() => server.close());

test('healthz answers ok', async () => {
  const res = await fetch(`${base()}/healthz`);
  assert.strictEqual(res.status, 200);
  assert.deepStrictEqual(await res.json(), { status: 'ok' });
});

test('root answers with service name & time', async () => {
  const body = await (await fetch(`${base()}/`)).json();
  assert.strictEqual(body.service, '${{ values.name }}');
  assert.ok(!Number.isNaN(Date.parse(body.time)));
});

test('unknown path is 404', async () => {
  assert.strictEqual((await fetch(`${base()}/nope`)).status, 404);
});
