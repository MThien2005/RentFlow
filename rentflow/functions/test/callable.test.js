'use strict';

const { before, after, test } = require('node:test');
const assert = require('node:assert/strict');
const { createHash, randomUUID } = require('node:crypto');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

let app;
let auth;
const password = 'Test-password-42!';

before(() => {
  if (!process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIRESTORE_EMULATOR_HOST ||
      process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
    throw new Error('Tests require the demo-rentflow Auth and Firestore emulators.');
  }
  app = initializeApp({ projectId: 'demo-rentflow' }, 'callable-tests');
  auth = getAuth(app);
});

after(async () => {
  if (app) await deleteApp(app);
});

async function signIn(email) {
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=emulator`,
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  assert.equal(response.status, 200);
  return (await response.json()).idToken;
}

async function call(name, token, data = {}) {
  const response = await fetch(`http://127.0.0.1:5009/demo-rentflow/us-central1/${name}`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify({ data }),
  });
  return { status: response.status, body: await response.json() };
}

test('callable endpoints require verified Auth and assign the server role', async () => {
  const email = `${randomUUID()}@example.invalid`;
  const user = await auth.createUser({ email, password, emailVerified: false });
  const token = await signIn(email);
  const input = { fullName: 'Test User', phoneNumber: '0900000000' };
  assert.equal((await call('registerOwner', null, input)).status, 401);
  assert.equal((await call('registerOwner', token, input)).status, 400);
  await auth.updateUser(user.uid, { emailVerified: true });
  const verifiedToken = await signIn(email);
  const created = await call('registerOwner', verifiedToken, input);
  assert.equal(created.status, 200);
  assert.equal(created.body.result.status, 'created');
  const limits = getFirestore(app).collection('AuthRegistrationLimits');
  const doc = (scope, value) => limits.doc(createHash('sha256').update(`${scope}:${value}`).digest('hex'));
  const refs = [doc('ip', '127.0.0.1'), doc('email', email.toLowerCase()), doc('uid', user.uid)];
  const before = await Promise.all(refs.map(async (ref) => (await ref.get()).get('attempts')));
  const retries = await Promise.all(Array.from({ length: 12 }, () => call('registerOwner', verifiedToken, input)));
  assert.ok(retries.every((result) => result.status === 200 && result.body.result.status === 'existing'));
  assert.deepEqual(await Promise.all(refs.map(async (ref) => (await ref.get()).get('attempts'))), before);
  const profile = await call('getMyProfile', verifiedToken);
  assert.equal(profile.status, 200);
  assert.equal(profile.body.result.role, 'OWNER');
  assert.equal((await call('registerOwner', verifiedToken, { ...input, role: 'MANAGER' })).status, 400);
  assert.equal((await call('registerOwner', verifiedToken, { ...input, fullName: 'Different' })).status, 429);
  assert.equal((await call('registerTenant', verifiedToken, input)).status, 429);
  await auth.updateUser(user.uid, { disabled: true });
  assert.notEqual((await call('getMyProfile', verifiedToken)).status, 200);
});
