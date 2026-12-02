'use strict';

const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { createRequire } = require('node:module');
const path = require('node:path');
const functionsRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, deleteApp } = functionsRequire('firebase-admin/app');
const { getFirestore } = functionsRequire('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the demo-rentflow Firestore emulator.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const db = getFirestore(app);
const script = path.resolve('scripts/prepare_spark_legacy.js');
const command = (...args) => spawnSync(process.execPath, [script, '--project', 'demo-rentflow', ...args], {
  encoding: 'utf8',
  env: process.env,
});
after(async () => deleteApp(app));

test('preparation checks identity, detects conflicts and creates only disabled protections', async () => {
  const first = db.doc('Users/legacy-a');
  const second = db.doc('Users/legacy-b');
  await first.create({ firebase_uid: 'legacy-uid-a', email: 'Legacy-A@example.invalid' });
  await second.create({ firebase_uid: 'legacy-uid-b', email: 'legacy-b@example.invalid' });

  const dryRun = command();
  assert.equal(dryRun.status, 0, dryRun.stderr);
  const plan = JSON.parse(dryRun.stdout);
  assert.equal(plan.mode, 'read-only');
  assert.equal(plan.users, 2);
  assert.equal((await db.doc('AuthRegistrationSettings/tenant').get()).exists, false);

  const missingApproval = command('--apply', '--expected-fingerprint', plan.fingerprint);
  assert.notEqual(missingApproval.status, 0);
  await second.update({ firebase_uid: 'legacy-uid-a' });
  assert.notEqual(command().status, 0);
  await second.update({ firebase_uid: 'legacy-uid-b' });
  await first.update({ email: 'changed@example.invalid' });
  const stale = command('--apply', '--confirm-no-concurrent-writes', '--expected-fingerprint', plan.fingerprint);
  assert.notEqual(stale.status, 0);
  assert.equal((await db.doc('AuthRegistrationSettings/tenant').get()).exists, false);

  await first.update({ email: 'Legacy-A@example.invalid' });
  await db.doc('AuthLegacyUidBlocks/legacy-uid-a').create({ legacy: true });
  assert.notEqual(command().status, 0);
  await db.doc('AuthLegacyUidBlocks/legacy-uid-a').delete();
  const freshPlan = JSON.parse(command().stdout);
  const applied = command('--apply', '--confirm-no-concurrent-writes', '--expected-fingerprint', freshPlan.fingerprint);
  assert.equal(applied.status, 0, applied.stderr);
  assert.equal((await db.doc('AuthRegistrationSettings/tenant').get()).get('enabled'), false);
  assert.equal((await db.doc('AuthEmailReservations/legacy-a@example.invalid').get()).get('firebase_uid'), 'legacy-uid-a');
  assert.equal((await db.doc('AuthLegacyUidBlocks/legacy-uid-b').get()).get('firebase_uid'), 'legacy-uid-b');
  assert.equal((await first.get()).get('email'), 'Legacy-A@example.invalid');
  assert.equal((await db.doc('AuthUidMappings/legacy-uid-a').get()).exists, false);
  assert.equal(command('--verify', '--expected-fingerprint', freshPlan.fingerprint).status, 0);
  await db.doc('AuthLegacyUidBlocks/legacy-uid-a').update({ firebase_uid: 'wrong-uid' });
  assert.notEqual(command('--verify', '--expected-fingerprint', freshPlan.fingerprint).status, 0);
  assert.notEqual(command().status, 0);
});

test('production cannot be targeted when an emulator is configured', () => {
  const result = spawnSync(process.execPath, [script, '--project', 'rentflow-2026'], {
    encoding: 'utf8',
    env: process.env,
  });
  assert.notEqual(result.status, 0);
});
