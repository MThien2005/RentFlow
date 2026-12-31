'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the Utility Readings Auth and Firestore emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const firestoreUrl = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const int = value => ({ integerValue: String(value) });
const stamp = value => ({ timestampValue: value });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${firestoreUrl}/${path}`, { headers: headers(user) });
const deleteDocument = (user, path) => fetch(`${firestoreUrl}/${path}`, { method: 'DELETE', headers: headers(user) });
const commit = (user, writes) => fetch(`${firestoreUrl}:commit`, {
  method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
});
const write = (path, fields, transforms = [], exists = false) => ({
  update: { name: name(path), fields },
  currentDocument: { exists },
  ...(transforms.length ? { updateTransforms: transforms } : {}),
});
const timestampTransforms = fields => fields.map(fieldPath => ({
  fieldPath, setToServerValue: 'REQUEST_TIME',
}));

async function account(email, role = 'OWNER') {
  const password = 'Utility-reading-test-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email,
    full_name: 'Utility Reading Rules Test', phone_number: '', role,
    account_status: 'ACTIVE',
  });
  await db.doc(`AuthUidMappings/${user.uid}`).set({
    user_document_id: user.uid, user_id: user.uid,
  });
  const response = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }) },
  );
  assert.equal(response.status, 200);
  return { uid: user.uid, token: (await response.json()).idToken };
}

function periodFields({ roomId, propertyId, type, month, year, previous, current,
  previousId = null, note = '' }) {
  const paddedMonth = String(month).padStart(2, '0');
  const periodStart = `${year}-${paddedMonth}-01T00:00:00.000Z`;
  return {
    room_id: str(roomId), property_id: str(propertyId),
    utility_type: str(type), unit: str(type === 'ELECTRICITY' ? 'kWh' : 'm³'),
    billing_period: str(`${paddedMonth}/${year}`),
    period_month: str(paddedMonth), period_year: str(String(year)),
    period_start: stamp(periodStart), previous_reading: int(previous),
    current_reading: int(current),
    previous_reading_id: previousId === null ? { nullValue: null } : str(previousId),
    reading_status: str('CONFIRMED'), recorded_by: str(owner.uid),
    confirmed_by: str(owner.uid), note: str(note),
  };
}

function meterWrites({ roomId, propertyId, month, year, electricityPrevious,
  electricityCurrent, waterPrevious, waterCurrent, electricityPreviousId = null,
  waterPreviousId = null, existingLocks = false }) {
  const key = `${year}${String(month).padStart(2, '0')}`;
  const electricityId = `${roomId}_${key}_ELECTRICITY`;
  const waterId = `${roomId}_${key}_WATER`;
  const electricityLockPath = `UtilityReadingLocks/${roomId}_ELECTRICITY`;
  const waterLockPath = `UtilityReadingLocks/${roomId}_WATER`;
  const lock = (type, readingId) => ({
    owner_id: str(owner.uid), property_id: str(propertyId), room_id: str(roomId),
    utility_type: str(type), current_reading_id: str(readingId),
  });
  return [
    write(`UtilityReadings/${electricityId}`, periodFields({
      roomId, propertyId, type: 'ELECTRICITY', month, year,
      previous: electricityPrevious, current: electricityCurrent,
      previousId: electricityPreviousId,
    }), timestampTransforms(['recorded_at', 'confirmed_at'])),
    write(`UtilityReadings/${waterId}`, periodFields({
      roomId, propertyId, type: 'WATER', month, year,
      previous: waterPrevious, current: waterCurrent, previousId: waterPreviousId,
    }), timestampTransforms(['recorded_at', 'confirmed_at'])),
    write(electricityLockPath, lock('ELECTRICITY', electricityId),
      timestampTransforms(['updated_at']), existingLocks),
    write(waterLockPath, lock('WATER', waterId),
      timestampTransforms(['updated_at']), existingLocks),
  ];
}

let owner, otherOwner, tenant, manager;
// The Auth/Firestore emulators can remain running between test invocations.
// Unique fixtures keep prior UtilityReadingLocks from turning create tests
// into accidental update attempts on a reused fixed document ID.
const testRunId = Date.now().toString(36);
const propertyId = `utility-reading-home-${testRunId}`;
const otherPropertyId = `utility-reading-other-home-${testRunId}`;
const roomId = `utility-reading-room-${testRunId}`;
const otherRoomId = `utility-reading-other-room-${testRunId}`;
const concurrentRoomId = `utility-reading-concurrent-room-${testRunId}`;
const invalidRoomId = `utility-reading-invalid-room-${testRunId}`;
const adjustedRoomId = `utility-reading-adjusted-room-${testRunId}`;
const correctionRoomId = `utility-reading-correction-room-${testRunId}`;
before(async () => {
  owner = await account(`utility-reading-owner-${testRunId}@example.invalid`);
  otherOwner = await account(`utility-reading-other-owner-${testRunId}@example.invalid`);
  tenant = await account(`utility-reading-tenant-${testRunId}@example.invalid`, 'TENANT');
  manager = await account(`utility-reading-manager-${testRunId}@example.invalid`, 'MANAGER');
  await db.doc(`Properties/${propertyId}`).set({ owner_id: owner.uid });
  await db.doc(`Properties/${otherPropertyId}`).set({ owner_id: otherOwner.uid });
  for (const [id, property] of [
    [roomId, propertyId], [concurrentRoomId, propertyId],
    [invalidRoomId, propertyId], [adjustedRoomId, propertyId],
    [correctionRoomId, propertyId],
    [otherRoomId, otherPropertyId],
  ]) {
    await db.doc(`Rooms/${id}`).set({ property_id: property, room_status: 'AVAILABLE' });
  }
});
after(async () => deleteApp(app));

test('Owner atomically creates confirmed first and next period readings with the prior value', async () => {
  const first = meterWrites({
    roomId, propertyId, month: 12, year: 2026,
    electricityPrevious: 120, electricityCurrent: 131,
    waterPrevious: 32, waterCurrent: 34,
  });
  const firstResponse = await commit(owner, first);
  assert.equal(firstResponse.status, 200, await firstResponse.text());
  const firstElectricId = `${roomId}_202612_ELECTRICITY`;
  const firstWaterId = `${roomId}_202612_WATER`;

  const secondResponse = await commit(owner, meterWrites({
    roomId, propertyId, month: 1, year: 2027,
    electricityPrevious: 131, electricityCurrent: 140,
    waterPrevious: 34, waterCurrent: 38,
    electricityPreviousId: firstElectricId, waterPreviousId: firstWaterId,
    existingLocks: true,
  }));
  assert.equal(secondResponse.status, 200, await secondResponse.text());
  const readResponse = await read(owner, `UtilityReadings/${roomId}_202701_ELECTRICITY`);
  assert.equal(readResponse.status, 200);
  const reading = await readResponse.json();
  assert.equal(reading.fields.previous_reading.integerValue, '131');
  assert.equal(reading.fields.current_reading.integerValue, '140');
  assert.equal(reading.fields.reading_status.stringValue, 'CONFIRMED');

  const queryResponse = await fetch(`${firestoreUrl}:runQuery`, {
    method: 'POST', headers: headers(owner),
    body: JSON.stringify({ structuredQuery: {
      from: [{ collectionId: 'UtilityReadings' }],
      where: { compositeFilter: { op: 'AND', filters: [
        { fieldFilter: { field: { fieldPath: 'room_id' }, op: 'EQUAL', value: str(roomId) } },
        { fieldFilter: { field: { fieldPath: 'property_id' }, op: 'EQUAL', value: str(propertyId) } },
      ] } },
    } }),
  });
  const queryRows = await queryResponse.json();
  assert.equal(queryResponse.status, 200);
  assert.equal(queryRows.filter(row => row.document).length, 4);
});

test('invalid, duplicate, immutable, and invoice-used readings cannot be changed', async () => {
  const bad = meterWrites({
    roomId: invalidRoomId, propertyId, month: 12, year: 2026,
    electricityPrevious: 40, electricityCurrent: 39,
    waterPrevious: 10, waterCurrent: 11,
  });
  assert.notEqual((await commit(owner, bad)).status, 200);

  const duplicate = await commit(owner, meterWrites({
    roomId, propertyId, month: 12, year: 2026,
    electricityPrevious: 120, electricityCurrent: 132,
    waterPrevious: 32, waterCurrent: 35,
  }));
  assert.notEqual(duplicate.status, 200);

  const reference = `UtilityReadings/${roomId}_202612_ELECTRICITY`;
  const invoiceId = `${roomId}_202612`;
  await db.doc(`Invoices/${invoiceId}`).set({
    invoice_id: invoiceId, room_id: roomId, billing_period: '12/2026',
    created_by: owner.uid,
  });
  await db.doc(`InvoiceDetails/${invoiceId}_1`).set({
    invoice_id: invoiceId, utility_reading_id: `${roomId}_202612_ELECTRICITY`,
  });
  const update = await commit(owner, [{
    update: { name: name(reference), fields: { current_reading: int(999) } },
    updateMask: { fieldPaths: ['current_reading'] },
    currentDocument: { exists: true },
  }]);
  assert.notEqual(update.status, 200);
  const deletion = await commit(owner, [{
    delete: name(reference), currentDocument: { exists: true },
  }]);
  assert.notEqual(deletion.status, 200);
});

test('a corrected previous reading is auditable and does not edit the confirmed source', async () => {
  const firstPeriod = await commit(owner, meterWrites({
    roomId: adjustedRoomId, propertyId, month: 12, year: 2026,
    electricityPrevious: 120, electricityCurrent: 150,
    waterPrevious: 30, waterCurrent: 40,
  }));
  assert.equal(firstPeriod.status, 200, await firstPeriod.text());
  const sourceId = `${adjustedRoomId}_202612_ELECTRICITY`;
  const targetId = `${adjustedRoomId}_202701_ELECTRICITY`;
  const target = periodFields({
    roomId: adjustedRoomId, propertyId, type: 'ELECTRICITY', month: 1,
    year: 2027, previous: 150, current: 160, previousId: sourceId,
    note: 'Chỉnh theo biên bản bàn giao',
  });
  const adjustment = {
    target_reading_id: str(targetId), room_id: str(adjustedRoomId),
    property_id: str(propertyId), utility_type: str('ELECTRICITY'),
    billing_period: str('01/2027'), source_reading_id: str(sourceId),
    original_previous_reading: int(150), adjusted_previous_reading: int(150),
    current_reading: int(160), reason: str('Đối chiếu biên bản bàn giao công tơ'),
    created_by: str(owner.uid),
  };
  const electricityLock = {
    owner_id: str(owner.uid), property_id: str(propertyId),
    room_id: str(adjustedRoomId), utility_type: str('ELECTRICITY'),
    current_reading_id: str(targetId),
  };
  const writes = [
    write(`UtilityReadings/${targetId}`, target,
      timestampTransforms(['recorded_at', 'confirmed_at'])),
    write(`UtilityReadingAdjustments/${targetId}`, adjustment,
      timestampTransforms(['created_at'])),
    write(`UtilityReadingLocks/${adjustedRoomId}_ELECTRICITY`, electricityLock,
      timestampTransforms(['updated_at']), true),
  ];
  const response = await commit(owner, writes);
  assert.equal(response.status, 200, await response.text());
  const source = await read(owner, `UtilityReadings/${sourceId}`);
  assert.equal(source.status, 200);
  assert.equal((await source.json()).fields.current_reading.integerValue, '150');
  assert.equal((await read(owner, `UtilityReadingAdjustments/${targetId}`)).status, 200);
  const forgedReason = structuredClone(writes);
  forgedReason[1].update.fields.reason = str('');
  assert.notEqual((await commit(owner, forgedReason)).status, 200);
});

test('confirmed latest reading can be corrected with immutable audit until its invoice is issued', async () => {
  const december = await commit(owner, meterWrites({
    roomId: correctionRoomId, propertyId, month: 12, year: 2026,
    electricityPrevious: 100, electricityCurrent: 125,
    waterPrevious: 20, waterCurrent: 30,
  }));
  assert.equal(december.status, 200, await december.text());
  const sourceId = `${correctionRoomId}_202612_ELECTRICITY`;
  const readingId = `${correctionRoomId}_202701_ELECTRICITY`;
  const january = await commit(owner, meterWrites({
    roomId: correctionRoomId, propertyId, month: 1, year: 2027,
    electricityPrevious: 125, electricityCurrent: 200,
    waterPrevious: 30, waterCurrent: 40,
    electricityPreviousId: sourceId,
    waterPreviousId: `${correctionRoomId}_202612_WATER`,
    existingLocks: true,
  }));
  assert.equal(january.status, 200, await january.text());
  const adjustmentId = `${readingId}_edit_000001`;
  const corrected = await commit(owner, [
    {
      update: { name: name(`UtilityReadings/${readingId}`), fields: {
        previous_reading: int(125), current_reading: int(205),
        adjustment_revision: int(1), last_adjustment_id: str(adjustmentId),
      } },
      updateMask: { fieldPaths: [
        'previous_reading', 'current_reading', 'adjustment_revision', 'last_adjustment_id',
      ] },
      currentDocument: { exists: true },
    },
    {
      update: { name: name(`UtilityReadingAdjustments/${adjustmentId}`), fields: {
        adjustment_id: str(adjustmentId), target_reading_id: str(readingId),
        room_id: str(correctionRoomId), property_id: str(propertyId),
        utility_type: str('ELECTRICITY'), billing_period: str('01/2027'),
        source_reading_id: str(sourceId),
        original_previous_reading: int(125), adjusted_previous_reading: int(125),
        original_current_reading: int(200), adjusted_current_reading: int(205),
        reason: str('Điều chỉnh trước khi phát hành hóa đơn'),
        created_by: str(owner.uid),
      } },
      currentDocument: { exists: false },
      updateTransforms: timestampTransforms(['created_at']),
    },
  ]);
  assert.equal(corrected.status, 200, await corrected.text());
  const saved = await read(owner, `UtilityReadings/${readingId}`);
  assert.equal((await saved.json()).fields.current_reading.integerValue, '205');
  assert.equal((await read(owner, `UtilityReadingAdjustments/${adjustmentId}`)).status, 200);
  const invoiceId = `${correctionRoomId}_202701`;
  await db.doc(`Invoices/${invoiceId}`).set({
    owner_id: owner.uid, property_id: propertyId,
    room_id: correctionRoomId, billing_period: '01/2027',
  });
  const afterIssue = await commit(owner, [{
    update: { name: name(`UtilityReadings/${readingId}`), fields: {
      current_reading: int(206), adjustment_revision: int(2),
      last_adjustment_id: str(`${readingId}_edit_000002`),
    } },
    updateMask: { fieldPaths: ['current_reading', 'adjustment_revision', 'last_adjustment_id'] },
    currentDocument: { exists: true },
  }, {
    update: { name: name(`UtilityReadingAdjustments/${readingId}_edit_000002`), fields: {
      adjustment_id: str(`${readingId}_edit_000002`), target_reading_id: str(readingId),
      room_id: str(correctionRoomId), property_id: str(propertyId),
      utility_type: str('ELECTRICITY'), billing_period: str('01/2027'),
      source_reading_id: str(sourceId),
      original_previous_reading: int(125), adjusted_previous_reading: int(125),
      original_current_reading: int(205), adjusted_current_reading: int(206),
      reason: str('Không được sửa sau khi phát hành'), created_by: str(owner.uid),
    } }, currentDocument: { exists: false },
    updateTransforms: timestampTransforms(['created_at']),
  }]);
  assert.notEqual(afterIssue.status, 200,
    'An issued invoice must lock the reading even for its Owner');
});

test('another Owner, Tenant, and Manager cannot read or write utility readings', async () => {
  assert.equal((await read(otherOwner, `UtilityReadings/${roomId}_202612_ELECTRICITY`)).status, 403);
  for (const user of [tenant, manager]) {
    assert.equal((await read(user, `UtilityReadings/${roomId}_202612_ELECTRICITY`)).status, 403);
    const result = await commit(user, meterWrites({
      roomId: otherRoomId, propertyId: otherPropertyId, month: 12, year: 2026,
      electricityPrevious: 0, electricityCurrent: 1,
      waterPrevious: 0, waterCurrent: 1,
    }));
    assert.notEqual(result.status, 200);
  }
  const crossOwner = await commit(owner, meterWrites({
    roomId: otherRoomId, propertyId: otherPropertyId, month: 12, year: 2026,
    electricityPrevious: 0, electricityCurrent: 1,
    waterPrevious: 0, waterCurrent: 1,
  }));
  assert.notEqual(crossOwner.status, 200);
});

test('simultaneous writes for the same room, type, and period allow only one commit', async () => {
  const make = current => meterWrites({
    roomId: concurrentRoomId, propertyId, month: 12, year: 2026,
    electricityPrevious: 5, electricityCurrent: current,
    waterPrevious: 2, waterCurrent: 3,
  });
  const responses = await Promise.all([
    commit(owner, make(6)),
    commit(owner, make(7)),
  ]);
  const statuses = responses.map(response => response.status);
  assert.equal(statuses.filter(status => status === 200).length, 1, statuses.join(','));
  assert.equal(statuses.filter(status => status !== 200).length, 1, statuses.join(','));
});

test('Owner Client SDK cannot bypass Backend lifecycle for service, rate, reading or personal notification deletion', async () => {
  const runId = `lifecycle-delete-${Date.now().toString(36)}`;
  const readingId = `${roomId}_${runId}_ELECTRICITY`;
  const serviceId = `service-${runId}`;
  const rateId = `rate-${runId}`;
  const noticeId = `notice-${runId}`;
  await db.doc(`UtilityReadings/${readingId}`).set({ room_id: roomId, property_id: propertyId, owner_id: owner.uid, utility_type: 'ELECTRICITY', reading_status: 'CONFIRMED' });
  await db.doc(`Services/${serviceId}`).set({ service_id: serviceId, owner_id: owner.uid, service_status: 'ACTIVE' });
  await db.doc(`UtilityRates/${rateId}`).set({ rate_id: rateId, property_id: propertyId, owner_id: owner.uid, utility_type: 'ELECTRICITY', effective_to: null });
  await db.doc(`Notifications/${noticeId}`).set({ notification_id: noticeId, recipient_user_id: owner.uid, owner_id: owner.uid });
  for (const path of [`UtilityReadings/${readingId}`, `Services/${serviceId}`, `UtilityRates/${rateId}`, `Notifications/${noticeId}`]) {
    const response = await deleteDocument(owner, path);
    assert.equal(response.status, 403, `${path}: ${await response.text()}`);
  }
});
