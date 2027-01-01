'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const functionsRequire = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = functionsRequire('firebase-admin/app');
const { getAuth } = functionsRequire('firebase-admin/auth');
const { getFirestore } = functionsRequire('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the demo-rentflow Firestore and Auth emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const firestoreUrl = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}:commit`;
const authUrl = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts`;

async function account(email, verified = true) {
  const password = 'Test-only-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: verified });
  const response = await fetch(`${authUrl}:signInWithPassword?key=fake-api-key`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return { uid: user.uid, email: user.email, token: (await response.json()).idToken };
}

const string = (value) => ({ stringValue: value });
const nil = { nullValue: null };
function write(path, fields) {
  return {
    update: { name: `${root}/${path}`, fields },
    currentDocument: { exists: false },
    updateTransforms: ['created_at', ...(['Users/', 'Tenants/', 'Properties/', 'Rooms/'].some((prefix) => path.startsWith(prefix)) ? ['updated_at'] : [])]
      .map((fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
  };
}

function registration(user, overrides = {}) {
  const uid = user.uid;
  const profile = {
    user_id: string(uid), firebase_uid: string(uid),
    full_name: string('Tenant Test'), email: string(user.email),
    phone_number: string('0900000000'), role: string('TENANT'),
    account_status: string('ACTIVE'), ...overrides,
  };
  return [
    write(`Users/${uid}`, profile),
    write(`AuthUidMappings/${uid}`, { user_document_id: string(uid), user_id: string(uid) }),
    write(`AuthEmailReservations/${user.email.toLowerCase()}`, { firebase_uid: string(uid) }),
  ];
}

function ownerRegistration(user, overrides = {}) {
  const writes = registration(user, {
    full_name: string('Owner Test'), phone_number: string(''),
    role: string('OWNER'), ...overrides,
  });
  return writes;
}

async function commit(token, writes) {
  return fetch(firestoreUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ writes }),
  });
}

function emulatorToken(uid, email) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    iss: 'https://securetoken.google.com/demo-rentflow', aud: 'demo-rentflow',
    sub: uid, user_id: uid, iat: now, exp: now + 3600, auth_time: now,
    email, email_verified: true, firebase: { sign_in_provider: 'password' },
  })}.`;
}

before(async () => {
  await db.collection('AuthRegistrationSettings').doc('tenant').set({ enabled: true });
  await db.collection('AuthRegistrationSettings').doc('owner').set({ enabled: true });
});
after(async () => deleteApp(app));

test('verified tenant creates account and auth mapping without a rental profile', async () => {
  const user = await account('tenant-spark@example.invalid');
  const results = await Promise.all([
    commit(user.token, registration(user)),
    commit(user.token, registration(user)),
  ]);
  assert.equal(results.filter((r) => r.status === 200).length, 1);
  assert.ok(results.some((r) => r.status === 403 || r.status === 409));
  const [profile, mapping, reservation] = await Promise.all([
    db.doc(`Users/${user.uid}`).get(), db.doc(`AuthUidMappings/${user.uid}`).get(),
    db.doc(`AuthEmailReservations/${user.email.toLowerCase()}`).get(),
  ]);
  assert.equal(profile.get('role'), 'TENANT');
  assert.equal(mapping.get('user_document_id'), profile.id);
  assert.equal((await db.doc(`Tenants/${user.uid}`).get()).exists, false);
  assert.equal(reservation.get('firebase_uid'), user.uid);
});

test('verified owner creates a single profile, mapping and reservation', async () => {
  const user = await account('owner-spark@example.invalid');
  const results = await Promise.all([
    commit(user.token, ownerRegistration(user)),
    commit(user.token, ownerRegistration(user)),
  ]);
  assert.equal(results.filter((r) => r.status === 200).length, 1);
  assert.ok(results.some((r) => r.status === 403 || r.status === 409));
  const [profile, mapping, reservation, tenant] = await Promise.all([
    db.doc(`Users/${user.uid}`).get(), db.doc(`AuthUidMappings/${user.uid}`).get(),
    db.doc(`AuthEmailReservations/${user.email.toLowerCase()}`).get(),
    db.doc(`Tenants/${user.uid}`).get(),
  ]);
  assert.equal(profile.get('role'), 'OWNER');
  assert.equal(profile.get('account_status'), 'ACTIVE');
  assert.equal(profile.get('firebase_uid'), user.uid);
  assert.equal(mapping.get('user_document_id'), profile.id);
  assert.equal(reservation.get('firebase_uid'), user.uid);
  assert.equal(tenant.exists, false);
  assert.notEqual((await commit(user.token, ownerRegistration(user, {
    full_name: string('Different Owner'),
  }))).status, 200);
});

test('owner registration requires activation, verified identity and a complete consistent batch', async () => {
  const unverified = await account('owner-unverified@example.invalid', false);
  assert.equal((await commit(unverified.token, ownerRegistration(unverified))).status, 403);
  const user = await account('owner-invalid@example.invalid');
  await db.doc('AuthRegistrationSettings/owner').delete();
  assert.equal((await commit(user.token, ownerRegistration(user))).status, 403);
  await db.doc('AuthRegistrationSettings/owner').set({ enabled: false });
  assert.equal((await commit(user.token, ownerRegistration(user))).status, 403);
  await db.doc('AuthRegistrationSettings/owner').set({ enabled: true });
  assert.equal((await commit(user.token, ownerRegistration(user).slice(0, 2))).status, 403);
  assert.equal((await commit(user.token, ownerRegistration(user, {
    firebase_uid: string('another-user'),
  }))).status, 403);
  assert.equal((await commit(user.token, ownerRegistration(user, {
    email: string('another@example.invalid'),
  }))).status, 403);
  assert.equal((await commit(user.token, ownerRegistration(user, {
    role: string('MANAGER'),
  }))).status, 403);
  assert.equal((await commit(user.token, ownerRegistration(user, {
    account_status: string('DISABLED'),
  }))).status, 403);
  const forgedMapping = ownerRegistration(user);
  forgedMapping[1].update.fields.user_document_id = string('another-user');
  assert.equal((await commit(user.token, forgedMapping)).status, 403);
  assert.equal((await commit(user.token, [
    ...ownerRegistration(user), write(`Tenants/${user.uid}`, { tenant_id: string(user.uid), user_id: string(user.uid) }),
  ])).status, 403);
  const legacy = await account('owner-legacy@example.invalid');
  await db.doc(`AuthEmailReservations/${legacy.email.toLowerCase()}`).set({ legacy: true });
  assert.equal((await commit(legacy.token, ownerRegistration(legacy))).status, 403);
  const legacyUid = await account('owner-legacy-uid@example.invalid');
  await db.doc(`AuthLegacyUidBlocks/${legacyUid.uid}`).set({ legacy: true });
  assert.equal((await commit(legacyUid.token, ownerRegistration(legacyUid))).status, 403);
  assert.equal((await db.doc(`Users/${user.uid}`).get()).exists, false);
});

test('tenant cannot register again as owner and owners cannot access other owners data', async () => {
  const tenant = await account('tenant-escalation@example.invalid');
  assert.equal((await commit(tenant.token, registration(tenant))).status, 200);
  assert.notEqual((await commit(tenant.token, ownerRegistration(tenant))).status, 200);
  const first = await account('owner-first@example.invalid');
  const second = await account('owner-second@example.invalid');
  assert.equal((await commit(first.token, ownerRegistration(first))).status, 200);
  assert.equal((await commit(second.token, ownerRegistration(second))).status, 200);
  const read = (user, path) => fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}/${path}`,
    { headers: { Authorization: `Bearer ${user.token}` } },
  );
  assert.equal((await read(first, `Users/${first.uid}`)).status, 200);
  assert.equal((await read(first, `Users/${second.uid}`)).status, 403);
  const update = {
    update: { name: `${root}/Users/${second.uid}`, fields: { full_name: string('Forged') } },
    updateMask: { fieldPaths: ['full_name'] }, currentDocument: { exists: true },
  };
  assert.equal((await commit(first.token, [update])).status, 403);
  assert.equal((await commit(first.token, [{ delete: `${root}/Users/${second.uid}` }])).status, 403);
  await db.doc('Properties/owner-second').set({ owner_id: second.uid });
  assert.equal((await read(first, 'Properties/owner-second')).status, 403);
  assert.equal((await read(second, 'Properties/owner-second')).status, 200);
  assert.equal((await commit(first.token, [write('Properties/forged', { owner_id: string(second.uid) })])).status, 403);
  assert.equal((await commit(first.token, [{ delete: `${root}/Properties/owner-second` }])).status, 403);
  assert.equal((await db.doc(`Users/${tenant.uid}`).get()).get('role'), 'TENANT');
});

test('legacy email and legacy UID reservations prevent new documents', async () => {
  const emailUser = await account('Legacy-Spark@example.invalid');
  await db.doc(`AuthEmailReservations/${emailUser.email.toLowerCase()}`).set({ legacy: true });
  assert.equal((await commit(emailUser.token, registration(emailUser))).status, 403);
  assert.equal((await db.doc(`Users/${emailUser.uid}`).get()).exists, false);

  const uidUser = await account('legacy-uid@example.invalid');
  await db.doc(`AuthLegacyUidBlocks/${uidUser.uid}`).set({ legacy: true });
  assert.equal((await commit(uidUser.token, registration(uidUser))).status, 403);
  assert.equal((await db.doc(`Users/${uidUser.uid}`).get()).exists, false);
});

test('existing mapping alone prevents a new owner profile for the same UID', async () => {
  const user = await account('mapping-only@example.invalid');
  await db.doc(`AuthUidMappings/${user.uid}`).set({
    user_document_id: 'existing-profile', user_id: 'existing-id',
  });
  assert.equal((await commit(user.token, ownerRegistration(user))).status, 403);
  assert.equal((await db.doc(`Users/${user.uid}`).get()).exists, false);
});

test('simultaneous different UIDs with the same normalized email cannot both register', async () => {
  const first = { uid: 'synthetic-first', email: 'Race@example.invalid' };
  const second = { uid: 'synthetic-second', email: 'race@example.invalid' };
  const results = await Promise.all([
    commit(emulatorToken(first.uid, first.email), registration(first)),
    commit(emulatorToken(second.uid, second.email), registration(second)),
  ]);
  assert.equal(results.filter((result) => result.status === 200).length, 1);
  assert.equal(results.filter((result) => result.status === 403 || result.status === 409).length, 1);
  const profiles = await Promise.all([
    db.doc(`Users/${first.uid}`).get(), db.doc(`Users/${second.uid}`).get(),
  ]);
  assert.equal(profiles.filter((profile) => profile.exists).length, 1);
});

test('unverified email, forged owner, partial batch and tenant linkage are denied', async () => {
  const unverified = await account('unverified-spark@example.invalid', false);
  assert.equal((await commit(unverified.token, registration(unverified))).status, 403);
  const user = await account('attacker-spark@example.invalid');
  assert.equal((await commit(user.token, registration(user, { role: string('OWNER') }))).status, 403);
  assert.equal((await commit(user.token, registration(user).slice(0, 2))).status, 403);
  const forged = registration(user);
  forged.push(write(`Tenants/${user.uid}`, { tenant_id: string(user.uid), user_id: string(user.uid) }));
  assert.equal((await commit(user.token, forged)).status, 403);
  const forgedMapping = registration(user);
  forgedMapping[1].update.fields.user_document_id = string('another-user');
  assert.equal((await commit(user.token, forgedMapping)).status, 403);
  const extraField = registration(user);
  extraField[0].update.fields.is_admin = { booleanValue: true };
  assert.equal((await commit(user.token, extraField)).status, 403);
  assert.equal((await commit(user.token, [registration(user)[2]])).status, 403);
  assert.equal((await commit(user.token, registration(user, {
    firebase_uid: string('another-user'),
  }))).status, 403);
  assert.equal((await commit(user.token, registration(user, {
    email: string('another@example.invalid'),
  }))).status, 403);
  assert.equal((await commit(user.token, registration(user, {
    phone_number: string('-------'),
  }))).status, 403);
  assert.equal((await db.doc(`Users/${user.uid}`).get()).exists, false);
});

test('tenant registration remains available without owner-registration activation', async () => {
  const user = await account('closed-spark@example.invalid');
  await db.doc('AuthRegistrationSettings/tenant').delete();
  assert.equal((await commit(user.token, registration(user))).status, 200);
  await db.doc('AuthRegistrationSettings/tenant').set({ enabled: false });
  const second = await account('closed-spark-2@example.invalid');
  assert.equal((await commit(second.token, registration(second))).status, 200);
  await db.doc('AuthRegistrationSettings/tenant').set({ enabled: true });
});

test('clients cannot modify role or read and write other users', async () => {
  const first = await account('first-spark@example.invalid');
  const second = await account('second-spark@example.invalid');
  assert.equal((await commit(first.token, registration(first))).status, 200);
  const update = {
    update: { name: `${root}/Users/${first.uid}`, fields: { role: string('OWNER') } },
    updateMask: { fieldPaths: ['role'] },
    currentDocument: { exists: true },
  };
  assert.equal((await commit(first.token, [update])).status, 403);
  update.update.fields = { account_status: string('DISABLED') };
  update.updateMask.fieldPaths = ['account_status'];
  assert.equal((await commit(first.token, [update])).status, 403);
  const response = await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}/Users/${first.uid}`,
    { headers: { Authorization: `Bearer ${second.token}` } },
  );
  assert.equal(response.status, 403);
  assert.equal((await commit(second.token, [update])).status, 403);
  assert.equal((await commit(first.token, [{ delete: `${root}/Users/${first.uid}` }])).status, 403);
  assert.equal((await commit(first.token, [{ delete: `${root}/Tenants/${first.uid}` }])).status, 403);
  const list = await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}/Users`,
    { headers: { Authorization: `Bearer ${first.token}` } },
  );
  assert.equal(list.status, 403);
  assert.equal((await commit(first.token, [write('Rooms/forged', {})])).status, 403);
  for (const target of [
    `AuthUidMappings/${first.uid}`,
    `Tenants/${first.uid}`,
    `AuthEmailReservations/${first.email.toLowerCase()}`,
  ]) {
    const otherRead = await fetch(
      `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}/${target}`,
      { headers: { Authorization: `Bearer ${second.token}` } },
    );
    assert.equal(otherRead.status, 403);
  }
  assert.equal((await db.doc(`Users/${first.uid}`).get()).get('role'), 'TENANT');
});

test('active owners can access only their properties and rooms and cannot delete them', async () => {
  const contractRules = process.env.CONTRACT_RULES === '1';
  const first = await account('property-owner-first@example.invalid');
  const second = await account('property-owner-second@example.invalid');
  const tenant = await account('property-tenant@example.invalid');
  assert.equal((await commit(first.token, ownerRegistration(first))).status, 200);
  assert.equal((await commit(second.token, ownerRegistration(second))).status, 200);
  assert.equal((await commit(tenant.token, registration(tenant))).status, 200);
  const property = (owner) => ({
    owner_id: string(owner.uid), property_name: string('House'), address: string('Address'),
    contact_info: { mapValue: {} }, note: string(''), property_status: string('ACTIVE'),
    floor_count: { integerValue: '2' },
  });
  const room = (id) => ({
    property_id: string(id), room_number: string('A01'), area: { integerValue: '30' },
    base_rent: { integerValue: '1000' }, room_status: string('AVAILABLE'),
    note: string(''),
    ...(!contractRules ? { floor: { integerValue: '1' }, room_type: string('Studio') } : {}),
  });
  const roomWrites = (roomId, propertyId, owner) => {
    const writes = [write(`Rooms/${roomId}`, room(propertyId))];
    if (contractRules) writes.push({
      update: { name: `${root}/ContractRoomLocks/${roomId}`, fields: {
        owner_id: string(owner.uid), property_id: string(propertyId),
        room_id: string(roomId), contract_id: nil,
      } },
      currentDocument: { exists: false },
      updateTransforms: [{ fieldPath: 'updated_at', setToServerValue: 'REQUEST_TIME' }],
    });
    return writes;
  };
  assert.equal((await commit(first.token, [write('Properties/first-house', property(first))])).status, 200);
  assert.equal((await commit(second.token, [write('Properties/second-house', property(second))])).status, 200);
  assert.equal((await commit(first.token, [write('Properties/forged-house', property(second))])).status, 403);
  assert.equal((await commit(tenant.token, [write('Properties/tenant-house', property(tenant))])).status, 403);
  assert.equal((await commit(first.token, roomWrites('first-room', 'first-house', first))).status, 200);
  assert.equal((await commit(first.token, roomWrites('forged-room', 'second-house', first))).status, 403);
  assert.equal((await commit(second.token, roomWrites('second-room', 'second-house', second))).status, 200);
  const read = (user, path) => fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}/${path}`,
    { headers: { Authorization: `Bearer ${user.token}` } },
  );
  assert.equal((await read(first, 'Properties/first-house')).status, 200);
  assert.equal((await read(first, 'Properties/second-house')).status, 403);
  assert.equal((await read(tenant, 'Properties/first-house')).status, 403);
  assert.equal((await read(first, 'Rooms/second-room')).status, 403);
  assert.equal((await read(tenant, 'Rooms/first-room')).status, 403);
  assert.equal((await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}/Properties/first-house`)).status, 403);
  const query = (user, collection, field, value) => fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}:runQuery`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${user.token}` },
      body: JSON.stringify({ structuredQuery: {
        from: [{ collectionId: collection }],
        where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: string(value) } },
      } }),
    },
  );
  const ownedProperties = await query(first, 'Properties', 'owner_id', first.uid);
  assert.equal(ownedProperties.status, 200);
  const ownedResults = (await ownedProperties.json()).filter((row) => row.document);
  assert.equal(ownedResults.length, 1);
  assert.equal(ownedResults[0].document.name, `${root}/Properties/first-house`);
  assert.equal((await query(first, 'Properties', 'owner_id', second.uid)).status, 403);
  assert.equal((await query(first, 'Rooms', 'property_id', 'first-house')).status, 200);
  assert.equal((await query(first, 'Rooms', 'property_id', 'second-house')).status, 403);
  assert.equal((await query(tenant, 'Properties', 'owner_id', first.uid)).status, 403);
  const unfilteredQuery = (token) => fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}:runQuery`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: JSON.stringify({ structuredQuery: { from: [{ collectionId: 'Properties' }] } }),
    },
  );
  assert.equal((await unfilteredQuery(first.token)).status, 403);
  assert.equal((await unfilteredQuery()).status, 403);
  const update = (path, field, value) => ({
    update: { name: `${root}/${path}`, fields: { [field]: value } },
    updateMask: { fieldPaths: [field] }, currentDocument: { exists: true },
    updateTransforms: [{ fieldPath: 'updated_at', setToServerValue: 'REQUEST_TIME' }],
  });
  assert.equal((await commit(first.token, [update('Properties/first-house', 'property_name', string('Updated'))])).status, 200);
  assert.equal((await commit(tenant.token, [update('Properties/first-house', 'property_name', string('forged'))])).status, 403);
  assert.equal((await commit(second.token, [update('Properties/first-house', 'property_name', string('forged'))])).status, 403);
  assert.equal((await commit(first.token, [update('Rooms/first-room', 'room_status', string('MAINTENANCE'))])).status, 200);
  assert.equal((await commit(first.token, [update('Properties/first-house', 'owner_id', string(second.uid))])).status, 403);
  assert.equal((await commit(first.token, [update('Rooms/first-room', 'property_id', string('second-house'))])).status, 403);
  assert.equal((await commit(first.token, [update('Rooms/second-room', 'room_number', string('forged'))])).status, 403);
  assert.equal((await commit(first.token, [{ delete: `${root}/Properties/first-house` }])).status, 403);
  assert.equal((await commit(first.token, [{ delete: `${root}/Rooms/first-room` }])).status, 403);
  await db.doc(`Users/${first.uid}`).update({ account_status: 'DISABLED' });
  assert.equal((await read(first, 'Properties/first-house')).status, 403);
  assert.equal((await commit(first.token, [update('Rooms/first-room', 'room_number', string('denied'))])).status, 403);
});
