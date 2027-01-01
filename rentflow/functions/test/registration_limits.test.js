'use strict';

const { before, after, test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { createRegistrationLimiter } = require('../registration_limits');

let app;
let db;
before(() => {
  if (!process.env.FIRESTORE_EMULATOR_HOST || process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
    throw new Error('Tests require the demo-rentflow Firestore emulator.');
  }
  app = initializeApp({ projectId: 'demo-rentflow' }, 'limit-tests');
  db = getFirestore(app);
});
after(async () => { if (app) await deleteApp(app); });

test('limits UID and email separately within their specified windows', async () => {
  let now = Date.now();
  const limiter = createRegistrationLimiter(db, () => now);
  const uid = randomUUID();
  const email = `${randomUUID()}@example.invalid`;
  for (let i = 0; i < 3; i++) await limiter.check({ uid, email });
  await assert.rejects(limiter.check({ uid, email }), { code: 'resource-exhausted' });
  now += 11 * 60 * 1000;
  await limiter.check({ uid });
  await assert.rejects(limiter.check({ email }), { code: 'resource-exhausted' });
  now += 20 * 60 * 1000;
  await limiter.check({ email });
});

test('limits ten attempts per IP including normalized IPv4-mapped IPv6', async () => {
  let now = Date.now();
  const limiter = createRegistrationLimiter(db, () => now);
  const ip = `192.0.2.${Math.floor(Math.random() * 200) + 1}`;
  for (let i = 0; i < 10; i++) await limiter.check({ ip });
  await assert.rejects(limiter.check({ ip: `::ffff:${ip}` }), { code: 'resource-exhausted' });
  now += 15 * 60 * 1000;
  await limiter.check({ ip });
  await assert.rejects(limiter.check({ ip: 'bad-ip' }), { code: 'failed-precondition' });
});

test('concurrent requests cannot exceed the UID threshold', async () => {
  const uid = randomUUID();
  const limiter = createRegistrationLimiter(db);
  const results = await Promise.allSettled(
    Array.from({ length: 5 }, () => limiter.check({ uid })),
  );
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 3);
  assert.equal(results.filter((result) =>
    result.status === 'rejected' && result.reason.code === 'resource-exhausted').length, 2);
});
