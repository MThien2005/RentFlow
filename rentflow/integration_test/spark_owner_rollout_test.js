'use strict';

const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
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
const script = path.resolve('scripts/owner_spark_rollout.js');
const run = (phase, additional = []) => JSON.parse(execFileSync(process.execPath, [
  script, '--project', 'demo-rentflow', '--phase', phase, ...additional,
], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }));
const options = (state) => [
  '--fingerprint', state.fingerprint, '--rules-sha256', state.rulesSha256,
];

after(async () => deleteApp(app));

test('Owner rollout requires a matching reservation and UID block or matching mapping', async () => {
  await Promise.all([
    db.doc('Users/legacy-document').set({
      user_id: 'legacy-id', firebase_uid: 'legacy-uid', email: 'Legacy@example.invalid',
    }),
    db.doc('AuthEmailReservations/legacy@example.invalid').set({ firebase_uid: 'legacy-uid' }),
    db.doc('AuthLegacyUidBlocks/legacy-uid').set({ firebase_uid: 'legacy-uid' }),
    db.doc('Users/tenant-uid').set({
      user_id: 'tenant-uid', firebase_uid: 'tenant-uid', email: 'tenant@example.invalid',
    }),
    db.doc('AuthEmailReservations/tenant@example.invalid').set({ firebase_uid: 'tenant-uid' }),
    db.doc('AuthUidMappings/tenant-uid').set({
      user_id: 'tenant-uid', user_document_id: 'tenant-uid',
    }),
    db.doc('AuthRegistrationSettings/tenant').set({ enabled: true }),
  ]);
  const state = run('inspect');
  assert.equal(state.users, 2);
  assert.equal(state.protectedByBlock, 1);
  assert.equal(state.protectedByMapping, 1);
  assert.equal(state.ownerEnabled, 'absent');
  assert.throws(() => run('prepare', options(state)));
  assert.equal((await db.doc('AuthRegistrationSettings/owner').get()).exists, false);

  await db.doc('AuthUidMappings/tenant-uid').update({ user_document_id: 'incorrect' });
  assert.throws(() => run('inspect'));
  assert.throws(() => run('prepare', [...options(state), '--confirm-no-concurrent-writes']));
  assert.equal((await db.doc('AuthRegistrationSettings/owner').get()).exists, false);
  await db.doc('AuthUidMappings/tenant-uid').update({ user_document_id: 'tenant-uid' });
  const updated = run('inspect');
  assert.notEqual(updated.fingerprint, state.fingerprint);
  assert.throws(() => run('prepare', [...options(state), '--confirm-no-concurrent-writes']));
  const prepared = run('prepare', [...options(updated), '--confirm-no-concurrent-writes']);
  assert.equal(prepared.ownerEnabled, false);
  assert.throws(() => run('prepare', [...options(updated), '--confirm-no-concurrent-writes']));
  const verifyOptions = [...options(updated), '--owner-update-time', prepared.ownerUpdateTime];
  assert.equal(run('verify', verifyOptions).ownerEnabled, false);
  await db.doc('AuthRegistrationSettings/owner').update({ marker: 'changed' });
  assert.throws(() => run('enable', [...verifyOptions, '--confirm-no-concurrent-writes']));
  const read = run('inspect');
  assert.equal(read.ownerEnabled, false);
  const refreshed = [...options(updated), '--owner-update-time', read.ownerUpdateTime];
  assert.equal(run('enable', [...refreshed, '--confirm-no-concurrent-writes']).ownerEnabled, true);
  assert.equal((await db.doc('AuthRegistrationSettings/tenant').get()).get('enabled'), true);
  assert.equal((await db.doc('Users/legacy-document').get()).get('firebase_uid'), 'legacy-uid');
  assert.equal((await db.doc('AuthLegacyUidBlocks/tenant-uid').get()).exists, false);
});
