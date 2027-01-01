'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore, Timestamp } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the Owner Invoice Auth and Firestore emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = value => ({ stringValue: value });
const int = value => ({ integerValue: String(value) });
const stamp = value => ({ timestampValue: value.toISOString() });
const nul = { nullValue: null };
const requestTime = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const name = path => `${root}/${path}`;
const headers = user => ({
  'Content-Type': 'application/json',
  ...(user ? { Authorization: `Bearer ${user.token}` } : {}),
});
const read = (user, path) => fetch(`${url}/${path}`, { headers: headers(user) });
async function commit(user, writes, { stopAfterFirstDraftProgress = false } = {}) {
  const parentPath = writes.find(write =>
    write.update?.name.includes('/Invoices/') &&
    write.update.fields?.line_items?.arrayValue?.values)?.update?.name;
  const targetInvoiceId = parentPath?.split('/').at(-1) ?? invoiceId;
  const targetContractId = writes.find(write => write.update?.name === parentPath)
    ?.update?.fields?.contract_id?.stringValue ?? contractId;
  const parentIndex = writes.findIndex(write =>
    write.update?.name.endsWith(`/Invoices/${targetInvoiceId}`) &&
    write.update.fields?.line_items?.arrayValue?.values);
  const summaryIndex = writes.findIndex(write =>
    write.update?.name.endsWith(`/ContractBillingSummaries/${targetContractId}`));
  if (parentIndex < 0 || summaryIndex < 0) {
    return fetch(`${url}:commit`, {
      method: 'POST', headers: headers(user), body: JSON.stringify({ writes }),
    });
  }
  const parentWrite = structuredClone(writes[parentIndex]);
  const parentFields = parentWrite.update.fields;
  const lineValues = parentFields.line_items.arrayValue.values;
  delete parentFields.line_items;
  parentFields.staged_detail_count = int(0);
  parentFields.staged_total_amount = int(0);
  parentFields.planned_detail_amounts = encode(lineValues.map(value =>
    Number(value.mapValue.fields.amount.integerValue)));
  parentFields.invoice_status = str('DRAFT');
  parentFields.issued_at = nul;
  delete parentWrite.updateTransforms;
  parentWrite.updateTransforms = [requestTime('created_at'), requestTime('updated_at')];
  let response = await fetch(`${url}:commit`, {
    method: 'POST', headers: headers(user), body: JSON.stringify({ writes: [parentWrite] }),
  });
  if (!response.ok) return response;
  const stagedIds = [];
  let stagedTotal = 0;
  for (const [lineIndex, value] of lineValues.entries()) {
    const lineFields = value.mapValue.fields;
    const detailId = lineFields.invoice_detail_id.stringValue;
    lineFields.line_index = int(lineIndex);
    stagedIds.push(detailId);
    stagedTotal += Number(lineFields.amount.integerValue);
    response = await fetch(`${url}:commit`, {
      method: 'POST', headers: headers(user),
      body: JSON.stringify({ writes: [
        createRaw(`InvoiceDetails/${detailId}`, lineFields),
        update(`Invoices/${targetInvoiceId}`, {
          staged_detail_count: stagedIds.length,
          staged_total_amount: stagedTotal,
        }, ['updated_at']),
      ] }),
    });
    if (!response.ok) {
      console.error('atomic staged invoice line/progress failed', detailId,
        await response.clone().text());
      return response;
    }
    if (stopAfterFirstDraftProgress && lineIndex == 0) return response;
  }
  const finalParent = update(`Invoices/${targetInvoiceId}`, {
    invoice_status: 'UNPAID',
  }, ['issued_at', 'updated_at']);
  const finalWrites = [finalParent, writes[summaryIndex],
    ...writes.filter((_, index) => index !== parentIndex && index !== summaryIndex)];
  return fetch(`${url}:commit`, {
    method: 'POST', headers: headers(user), body: JSON.stringify({ writes: finalWrites }),
  });
}
const runQuery = (user, collection, field, value, secondField, secondValue) => fetch(`${url}:runQuery`, {
  method: 'POST', headers: headers(user),
  body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: collection }],
    where: secondField
      ? { compositeFilter: { op: 'AND', filters: [
        { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: str(value) } },
        { fieldFilter: { field: { fieldPath: secondField }, op: 'EQUAL', value: str(secondValue) } },
      ] } }
      : { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: str(value) } },
  } }),
});

function encode(value) {
  if (value === null) return nul;
  if (typeof value === 'boolean') return { booleanValue: value };
  if (typeof value === 'string') return str(value);
  if (typeof value === 'number') return int(value);
  if (value instanceof Date) return stamp(value);
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  if (typeof value === 'object') return { mapValue: { fields: fields(value) } };
  throw new TypeError(`Unsupported fixture type: ${typeof value}`);
}
function fields(value) {
  return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, encode(item)]));
}
function create(path, data, transforms = []) {
  return {
    update: { name: name(path), fields: fields(data) },
    currentDocument: { exists: false },
    ...(transforms.length ? { updateTransforms: transforms.map(requestTime) } : {}),
  };
}
function update(path, data, transforms = []) {
  return {
    update: { name: name(path), fields: fields(data) },
    updateMask: { fieldPaths: Object.keys(data) },
    currentDocument: { exists: true },
    ...(transforms.length ? { updateTransforms: transforms.map(requestTime) } : {}),
  };
}
function remove(path) {
  return { delete: name(path), currentDocument: { exists: true } };
}
function createRaw(path, fields, transforms = []) {
  return {
    update: { name: name(path), fields },
    currentDocument: { exists: false },
    ...(transforms.length ? { updateTransforms: transforms.map(requestTime) } : {}),
  };
}
function mapField(fields) {
  return { mapValue: { fields } };
}
async function invoiceDeletionWrites(user, deletionId) {
  const invoiceResponse = await read(user, `Invoices/${invoiceId}`);
  assert.equal(invoiceResponse.status, 200);
  const invoiceDocument = await invoiceResponse.json();
  const summarySnapshot = await db.doc(`ContractBillingSummaries/${contractId}`).get();
  const summary = summarySnapshot.data();
  const invoiceAmount = invoiceDocument.fields.total_amount.integerValue * 1;
  const embedded = invoiceDocument.fields.line_items?.arrayValue?.values;
  const detailDocuments = [];
  if (embedded) {
    detailDocuments.push(...embedded);
  } else {
    for (const id of invoiceDocument.fields.detail_ids.arrayValue.values) {
      const response = await read(user, `InvoiceDetails/${id.stringValue}`);
      assert.equal(response.status, 200);
      detailDocuments.push(mapField((await response.json()).fields));
    }
  }
  const details = { arrayValue: { values: detailDocuments } };
  const snapshot = mapField(invoiceDocument.fields);
  const auditFields = {
    deletion_id: str(deletionId), invoice_id: str(invoiceId),
    owner_id: str(owner.uid), deleted_by: str(user.uid),
    invoice_snapshot: snapshot, detail_snapshots: details,
    deleted_at: { timestampValue: new Date().toISOString() },
  };
  const pointerFields = {
    deletion_id: str(deletionId), invoice_id: str(invoiceId),
    owner_id: str(owner.uid), deleted_by: str(user.uid),
    deleted_at: { timestampValue: new Date().toISOString() },
  };
  // Both timestamps use server transforms and therefore resolve to request.time.
  delete auditFields.deleted_at;
  delete pointerFields.deleted_at;
  const pointerPath = `InvoiceDeletionAuditPointers/${invoiceId}`;
  const pointerExists = (await db.doc(pointerPath).get()).exists;
  const pointerWrite = pointerExists
    ? {
        update: { name: name(pointerPath), fields: pointerFields },
        updateMask: { fieldPaths: Object.keys(pointerFields) },
        currentDocument: { exists: true },
        updateTransforms: [requestTime('deleted_at')],
      }
    : createRaw(pointerPath, pointerFields, ['deleted_at']);
  return [
    createRaw(`InvoiceDeletionAudits/${deletionId}`, auditFields, ['deleted_at']),
    pointerWrite,
    ...(embedded ? [] : invoiceDocument.fields.detail_ids.arrayValue.values.map(item =>
      remove(`InvoiceDetails/${item.stringValue}`))),
    remove(`Notifications/${invoiceId}_OWNER`),
    remove(`Notifications/${invoiceId}_TENANT`),
    remove(`Invoices/${invoiceId}`),
    update(`ContractBillingSummaries/${contractId}`, {
      unpaid_invoice_count: summary.unpaid_invoice_count - 1,
      last_operation_type: 'INVOICE_DELETED',
      last_operation_id: invoiceId, last_invoice_id: invoiceId,
      updated_at: new Date(),
    }, ['updated_at']),
  ];
}

async function account(email, role = 'OWNER') {
  const password = 'Owner-invoice-test-password-42!';
  const user = await auth.createUser({ email, password, emailVerified: true });
  await db.doc(`Users/${user.uid}`).set({
    user_id: user.uid, firebase_uid: user.uid, email, full_name: 'Emulator Test',
    phone_number: '', role, account_status: 'ACTIVE',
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

const roomId = 'invoice-room';
const propertyId = 'invoice-home';
const tenantId = 'invoice-tenant-profile';
const contractId = 'invoice-contract';
const invoiceId = `${roomId}_202612`;
const periodStart = new Date('2026-12-01T00:00:00.000Z');
const periodEnd = new Date('2026-12-31T00:00:00.000Z');

function invoiceFields(owner) {
  const lines = [
    line('RENT', 'Rent', 1, 1000000, 1000000, 'tháng', `${invoiceId}_0`),
    line('ELECTRICITY', 'Electricity', 10, 5000, 50000, 'kWh', `${invoiceId}_ELECTRICITY`, {
      utility_reading_id: `${roomId}_202612_ELECTRICITY`, utility_rate_id: 'invoice-electricity-rate',
      previous_reading: 90, current_reading: 100,
    }),
    line('WATER', 'Water', 2, 15000, 30000, 'm³', `${invoiceId}_WATER`, {
      utility_reading_id: `${roomId}_202612_WATER`, utility_rate_id: 'invoice-water-rate',
      previous_reading: 18, current_reading: 20,
    }),
    line('SERVICE', 'Internet', 1, 20000, 20000, 'tháng', `${invoiceId}_SERVICE_invoice-internet`, {
      service_id: 'invoice-internet', applied_service_id: 'invoice-internet-application',
    }),
  ];
  return {
    invoice_id: invoiceId, invoice_type: 'REGULAR',
    final_settlement_contract_id: null, final_settlement_tenant_id: null,
    final_settlement_move_out_date: null, final_settlement_prior_invoice_id: null,
    room_id: roomId,
    contract_id: contractId, tenant_id: tenantId,
    tenant_name: 'Invoice Tenant', tenant_user_id: tenant.uid,
    owner_id: owner.uid, property_id: propertyId, property_name: 'Owned Home', room_code: 'A01',
    billing_period: '12/2026', period_start: periodStart, period_end: periodEnd,
    monthly_rent_snapshot: 1000000, detail_count: lines.length,
    rent_calculation_method: 'ACTUAL_DAYS', rent_days: 31, rent_period_days: 31,
    rent_start_date: periodStart, rent_end_date: periodEnd,
    electricity_billing_mode: 'BY_KWH', water_billing_mode: 'BY_M3',
    electricity_person_count: null, water_person_count: null,
    detail_ids: lines.map(item => item.invoice_detail_id), line_items: lines,
    total_amount: lines.reduce((sum, item) => sum + item.amount, 0),
    created_by: owner.uid, due_date: new Date('2027-01-05T00:00:00.000Z'),
    invoice_status: 'UNPAID',
    cancellation_reason: null, confirmed_by: null,
  };
}
function line(fee_type, description, quantity, unit_price, amount, unit, invoice_detail_id, overrides = {}) {
  return {
    invoice_detail_id, fee_type, description, quantity, unit_price, amount, unit,
    service_id: null,
    applied_service_id: null, utility_reading_id: null, utility_rate_id: null,
    previous_reading: null, current_reading: null,
    utility_type: ['ELECTRICITY', 'WATER'].includes(fee_type) ? fee_type : null,
    utility_billing_mode: fee_type === 'ELECTRICITY' ? 'BY_KWH' :
      fee_type === 'WATER' ? 'BY_M3' : null,
    person_count: null,
    ...(fee_type === 'RENT' ? {
      monthly_rent_snapshot: 1000000, rent_calculation_method: 'ACTUAL_DAYS',
      rent_days: 31, rent_period_days: 31,
      rent_start_date: periodStart, rent_end_date: periodEnd,
    } : {}),
    ...overrides,
  };
}
function manualLine(description, unit_price, amount, invoice_detail_id, charge_kind) {
  return {
    invoice_detail_id, fee_type: 'OTHER', description, quantity: 1,
    unit_price, amount, charge_kind,
  };
}
function detailFields(owner, snapshot) {
  return {
    ...snapshot, invoice_id: invoiceId, contract_id: contractId, tenant_id: tenantId,
    tenant_user_id: tenant.uid, owner_id: owner.uid, property_id: propertyId,
    billing_period: '12/2026',
  };
}
function detailWrite(owner, snapshot) {
  return create(`InvoiceDetails/${snapshot.invoice_detail_id}`, detailFields(owner, snapshot));
}
function setEmbeddedLines(parent, lines, actor = owner) {
  parent.detail_count = int(lines.length);
  parent.detail_ids = encode(lines.map(item => item.invoice_detail_id));
  parent.line_items = encode(lines.map(item => ({
    ...item, invoice_id: invoiceId, contract_id: contractId,
    tenant_id: tenantId, tenant_user_id: tenant.uid, owner_id: actor.uid,
    property_id: propertyId, billing_period: '12/2026',
  })));
  parent.total_amount = int(lines.reduce((total, item) => total + item.amount, 0));
}
function setEmbeddedLineField(parent, index, field, value) {
  parent.line_items.arrayValue.values[index].mapValue.fields[field] = encode(value);
}
function notificationFields(owner, role, recipientId) {
  const isTenant = role === 'TENANT';
  const id = `${invoiceId}_${role}`;
  const period = '12/2026';
  return create(`Notifications/${id}`, {
    notification_id: id,
    notification_type: 'INVOICE_ISSUED',
    recipient_user_id: recipientId,
    recipient_role: role,
    owner_id: owner.uid,
    tenant_id: tenantId,
    invoice_id: invoiceId,
    billing_period: period,
    title: isTenant ? 'Hóa đơn mới' : 'Hóa đơn đã phát hành',
    body: isTenant
      ? `Hóa đơn kỳ ${period} đã được phát hành.`
      : `Đã phát hành hóa đơn kỳ ${period}.`,
    is_read: false,
    read_at: null,
  }, ['created_at']);
}
function invoiceWritesWithLines(owner, lines, modes = {}) {
  const invoice = invoiceFields(owner);
  const rentMethod = modes.rentCalculationMethod ?? 'ACTUAL_DAYS';
  const rentDays = modes.rentDays ?? 31;
  const rentStartDate = modes.rentStartDate ?? periodStart;
  const rentEndDate = modes.rentEndDate ?? periodEnd;
  invoice.rent_calculation_method = rentMethod;
  invoice.rent_days = rentDays;
  invoice.rent_start_date = rentStartDate;
  invoice.rent_end_date = rentEndDate;
  for (const rentLine of lines.filter(item => item.fee_type === 'RENT')) {
    rentLine.rent_calculation_method = rentMethod;
    rentLine.rent_days = rentDays;
    rentLine.rent_start_date = rentStartDate;
    rentLine.rent_end_date = rentEndDate;
  }
  invoice.electricity_billing_mode = modes.electricity ?? 'BY_KWH';
  invoice.water_billing_mode = modes.water ?? 'BY_M3';
  invoice.electricity_person_count = invoice.electricity_billing_mode === 'BY_PERSON' ? (modes.electricityPeople ?? 3) : null;
  invoice.water_person_count = invoice.water_billing_mode === 'BY_PERSON' ? (modes.waterPeople ?? 3) : null;
  invoice.detail_count = lines.length;
  invoice.detail_ids = lines.map(item => item.invoice_detail_id);
  invoice.line_items = lines.map(item => ({
    ...item,
    invoice_id: invoiceId,
    contract_id: contractId,
    tenant_id: tenantId,
    tenant_user_id: tenant.uid,
    owner_id: owner.uid,
    property_id: propertyId,
    billing_period: '12/2026',
  }));
  invoice.total_amount = lines.reduce((total, item) => total + item.amount, 0);
  invoice.invoice_status = 'DRAFT';
  invoice.issued_at = null;
  return [create(`Invoices/${invoiceId}`, invoice, ['created_at', 'updated_at']),
    update(`ContractBillingSummaries/${contractId}`, {
      unpaid_invoice_count: 1,
      last_operation_type: 'INVOICE_ISSUED', last_operation_id: invoiceId,
      last_invoice_id: invoiceId, updated_at: new Date(),
    }, ['updated_at'])];
}
function validInvoiceWrites(owner) {
  return invoiceWritesWithLines(owner, invoiceFields(owner).line_items);
}
function finalSettlementWrites(owner, invoiceLines = null,
  moveOutDate = new Date('2026-12-31T00:00:00.000Z')) {
  const finalId = `${roomId}_FINAL_${contractId}`;
  const lines = invoiceLines ?? [
    manualLine('Final settlement surcharge', 190000, 190000,
      `${finalId}_ADJUSTMENT_0`, 'SURCHARGE'),
  ];
  const writes = invoiceWritesWithLines(owner, lines, {
    electricity: 'BY_KWH', water: 'BY_M3',
  });
  const parent = writes.find(write => write.update?.name.endsWith(`/Invoices/${invoiceId}`));
  const parentData = parent.update.fields;
  parent.update.name = name(`Invoices/${finalId}`);
  parentData.invoice_id = str(finalId);
  parentData.invoice_type = str('FINAL_SETTLEMENT');
  parentData.final_settlement_contract_id = str(contractId);
  parentData.final_settlement_tenant_id = str(tenantId);
  parentData.final_settlement_prior_invoice_id = str(invoiceId);
  parentData.final_settlement_move_out_date = stamp(moveOutDate);
  parentData.rent_end_date = stamp(moveOutDate);
  parentData.rent_days = int(moveOutDate.getUTCDate());
  parentData.detail_ids = encode(lines.map(item => item.invoice_detail_id));
  parentData.line_items = encode(lines.map(item => ({
    ...item, invoice_id: finalId, contract_id: contractId, tenant_id: tenantId,
    tenant_user_id: tenant.uid, owner_id: owner.uid, property_id: propertyId,
    billing_period: '12/2026',
  })));
  parentData.total_amount = int(lines.reduce((sum, item) => sum + item.amount, 0));
  parentData.detail_count = int(lines.length);
  const summary = writes.find(write => write.update?.name.endsWith(`/ContractBillingSummaries/${contractId}`));
  summary.update.fields.last_operation_id = str(finalId);
  summary.update.fields.last_invoice_id = str(finalId);
  return writes;
}
function sevenLineInvoiceWrites(actor) {
  const lines = invoiceFields(owner).line_items;
  for (const [serviceId, applicationId, description, amount] of [
    ['invoice-parking', 'invoice-parking-application', 'Parking', 10000],
    ['invoice-storage', 'invoice-storage-application', 'Storage', 15000],
    ['invoice-cleaning', 'invoice-cleaning-application', 'Cleaning', 5000],
  ]) {
    lines.push(line(
      'SERVICE', description, 1, amount, amount, 'tháng',
      `${invoiceId}_SERVICE_${serviceId}`,
      { service_id: serviceId, applied_service_id: applicationId },
    ));
  }
  return invoiceWritesWithLines(actor, lines);
}

function partialRentWrites(owner, method, rentAmount) {
  const rentStart = new Date('2026-12-07T00:00:00.000Z');
  const lines = invoiceFields(owner).line_items;
  Object.assign(lines[0], {
    description: `Rent ${method} 25/31`,
    unit_price: rentAmount,
    amount: rentAmount,
    rent_days: 25,
    rent_start_date: rentStart,
  });
  const writes = invoiceWritesWithLines(owner, lines, {
    rentCalculationMethod: method,
    rentDays: 25,
    rentStartDate: rentStart,
  });
  writes[0].update.fields.total_amount = int(
    lines.reduce((total, item) => total + item.amount, 0),
  );
  return writes;
}

async function clearInvoiceAndLines() {
  for (const suffix of ['_0', '_1', '_2', '_3', '_4', '_5', '_6', '_ELECTRICITY', '_WATER', '_SERVICE_invoice-internet', '_SERVICE_invoice-existing-catalog', '_SERVICE_invoice-parking', '_SERVICE_invoice-storage', '_SERVICE_invoice-cleaning', '_ADJUSTMENT_0', '_ADJUSTMENT_1', '_ADJUSTMENT_2']) {
    await db.doc(`InvoiceDetails/${invoiceId}${suffix}`).delete();
  }
  await db.doc(`Invoices/${invoiceId}`).delete();
  const finalId = `${roomId}_FINAL_${contractId}`;
  await db.doc(`Invoices/${finalId}`).delete();
  for (const suffix of ['_ELECTRICITY', '_WATER', '_0', '_ADJUSTMENT_0']) {
    await db.doc(`InvoiceDetails/${finalId}${suffix}`).delete();
  }
  const finalPayments = await db.collection('PaymentTransactions')
    .where('invoice_id', '==', finalId).get();
  for (const payment of finalPayments.docs) await payment.ref.delete();
  const finalNotifications = await db.collection('Notifications')
    .where('invoice_id', '==', finalId).get();
  for (const notification of finalNotifications.docs) await notification.ref.delete();
  if (owner) await db.doc(`ContractBillingSummaries/${contractId}`).set({
    contract_id: contractId, owner_id: owner.uid, unpaid_invoice_count: 0,
    initialized: true, schema_version: 2, updated_at: new Date(),
    last_operation_type: 'MIGRATION', last_operation_id: 'test-reset', last_invoice_id: '',
  });
  await db.doc(`Notifications/${invoiceId}_OWNER`).delete();
  await db.doc(`Notifications/${invoiceId}_TENANT`).delete();
  await db.doc(`InvoiceDeletionAuditPointers/${invoiceId}`).delete();
  const archives = await db.collection('InvoiceDeletionAudits')
    .where('invoice_id', '==', invoiceId).get();
  for (const archive of archives.docs) await archive.ref.delete();
}

async function expectClientDenied(user, writes, message) {
  const response = await commit(user, writes);
  assert.equal(response.status, 403, `${message}: ${response.status}`);
}

let owner, otherOwner, tenant, manager;
before(async () => {
  owner = await account('invoice-owner@example.invalid');
  otherOwner = await account('invoice-other@example.invalid');
  tenant = await account('invoice-tenant@example.invalid', 'TENANT');
  manager = await account('invoice-manager@example.invalid', 'MANAGER');
  await db.doc(`Properties/${propertyId}`).set({ owner_id: owner.uid, property_name: 'Owned Home' });
  await db.doc('Properties/invoice-other-home').set({ owner_id: otherOwner.uid, property_name: 'Other Home' });
  await db.doc(`Rooms/${roomId}`).set({
    property_id: propertyId, room_number: 'A01',
    electricity_billing_mode: 'BY_KWH', water_billing_mode: 'BY_M3',
  });
  await db.doc('Rooms/invoice-other-room').set({ property_id: 'invoice-other-home', room_number: 'B01' });
  await db.doc(`Tenants/${tenantId}`).set({ tenant_id: tenantId, owner_id: owner.uid,
    full_name: 'Invoice Tenant', user_id: tenant.uid, link_status: 'LINKED' });
  await db.doc(`Contracts/${contractId}`).set({
    owner_id: owner.uid, property_id: propertyId, room_id: roomId,
    tenant_id: tenantId, representative_tenant_id: tenantId,
    contract_status: 'ACTIVE', start_date: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    end_date: Timestamp.fromDate(new Date('2027-12-31T00:00:00.000Z')),
    monthly_rent: 1000000,
    occupant_count: 3,
  });
  await db.doc(`ContractBillingSummaries/${contractId}`).set({
    contract_id: contractId, owner_id: owner.uid, unpaid_invoice_count: 1,
    initialized: true, schema_version: 2, updated_at: new Date(),
    last_operation_type: 'MIGRATION', last_operation_id: 'seed', last_invoice_id: '',
  });
  const seedService = async (id, serviceName, price, pricingType = 'FIXED', unit = 'tháng') =>
    db.doc(`Services/${id}`).set({
      owner_id: owner.uid,
      created_by: owner.uid,
      service_name: serviceName,
      description: '',
      pricing_type: pricingType,
      price,
      unit,
      service_status: 'ACTIVE',
      scope_type: 'SELECTED_PROPERTIES',
      property_ids: [propertyId],
      room_ids: [],
      created_at: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
      updated_at: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    });
  await db.doc(`UtilityReadings/${roomId}_202612_ELECTRICITY`).set({
    room_id: roomId, property_id: propertyId, billing_period: '12/2026',
    utility_type: 'ELECTRICITY', unit: 'kWh', reading_status: 'CONFIRMED',
    previous_reading: 90, current_reading: 100,
    recorded_by: owner.uid, confirmed_by: owner.uid,
  });
  await db.doc('UtilityRates/invoice-electricity-rate').set({
    property_id: propertyId, utility_type: 'ELECTRICITY', unit: 'kWh',
    unit_price: 5000, effective_from: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    effective_to: null, created_by: owner.uid,
  });
  await db.doc(`UtilityReadings/${roomId}_202612_WATER`).set({
    room_id: roomId, property_id: propertyId, billing_period: '12/2026',
    utility_type: 'WATER', unit: 'm³', reading_status: 'CONFIRMED',
    previous_reading: 18, current_reading: 20,
    recorded_by: owner.uid, confirmed_by: owner.uid,
  });
  await db.doc('UtilityRates/invoice-water-rate').set({
    property_id: propertyId, utility_type: 'WATER', unit: 'm³',
    unit_price: 15000, effective_from: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    effective_to: null, created_by: owner.uid,
  });
  await seedService('invoice-internet', 'Internet', 20000);
  await db.doc('AppliedServices/invoice-internet-application').set({
    service_id: 'invoice-internet', property_id: propertyId, room_id: roomId,
    price: 20000, effective_from: Timestamp.fromDate(new Date('2026-12-10T00:00:00.000Z')),
    effective_to: null,
  });
  await seedService('invoice-parking', 'Parking', 10000);
  await db.doc('AppliedServices/invoice-parking-application').set({
    service_id: 'invoice-parking', property_id: propertyId, room_id: roomId,
    price: 10000, effective_from: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    effective_to: null,
  });
  await seedService('invoice-storage', 'Storage', 15000);
  await db.doc('AppliedServices/invoice-storage-application').set({
    service_id: 'invoice-storage', property_id: propertyId, room_id: roomId,
    price: 15000, effective_from: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    effective_to: null,
  });
  await seedService('invoice-cleaning', 'Cleaning', 5000);
  await db.doc('AppliedServices/invoice-cleaning-application').set({
    service_id: 'invoice-cleaning', property_id: propertyId, room_id: roomId,
    price: 5000, effective_from: Timestamp.fromDate(new Date('2026-01-01T00:00:00.000Z')),
    effective_to: null,
  });
  await seedService('invoice-electricity-fixed', 'Electricity', 120000);
  await seedService('invoice-electricity-person', 'Electricity', 30000, 'PER_USE', 'person');
  await seedService('invoice-water-fixed', 'Water', 80000);
  await seedService('invoice-water-person', 'Water', 25000, 'PER_USE', 'person');
  const initialInvoice = invoiceFields(owner);
  delete initialInvoice.line_items;
  await db.doc(`Invoices/${invoiceId}`).set({ ...initialInvoice,
    created_at: Timestamp.fromDate(new Date('2026-12-01T00:00:00.000Z')),
    issued_at: Timestamp.fromDate(new Date('2026-12-01T00:00:00.000Z')) });
});
after(async () => deleteApp(app));

test('Owner reads own invoice and lines; other Owner, Tenant, and Manager cannot', async () => {
  assert.equal((await read(owner, `Invoices/${roomId}_202611`)).status, 403);
  assert.equal((await read(otherOwner, `Invoices/${roomId}_202611`)).status, 403);
  assert.equal((await read(owner, `Invoices/${invoiceId}`)).status, 200);
  assert.equal((await runQuery(owner, 'Invoices', 'room_id', roomId)).status, 200);
  assert.equal((await read(otherOwner, `Invoices/${invoiceId}`)).status, 403);
  assert.equal((await read(tenant, `Invoices/${invoiceId}`)).status, 200);
  assert.equal((await read(manager, `Invoices/${invoiceId}`)).status, 403);
  assert.equal((await runQuery(tenant, 'Notifications', 'recipient_user_id', tenant.uid)).status, 200);
  assert.equal((await runQuery(otherOwner, 'Notifications', 'recipient_user_id', tenant.uid)).status, 403);
  assert.equal((await runQuery(owner, 'Notifications', 'recipient_user_id', owner.uid)).status, 200);
  await db.doc(`Invoices/${invoiceId}`).delete();
  for (const suffix of ['_0', '_1', '_2', '_ELECTRICITY', '_WATER', '_SERVICE_invoice-internet']) {
    await db.doc(`InvoiceDetails/${invoiceId}${suffix}`).delete();
  }
  await db.doc(`Notifications/${invoiceId}_OWNER`).delete();
  await db.doc(`Notifications/${invoiceId}_TENANT`).delete();
  assert.equal((await commit(tenant, validInvoiceWrites(owner))).status, 403);
  assert.equal((await commit(manager, validInvoiceWrites(owner))).status, 403);
});

test('Client SDK cannot stage a DRAFT or make it visible to Tenant after billing moved to Backend', async () => {
  await clearInvoiceAndLines();
  const response = await commit(owner, validInvoiceWrites(owner), { stopAfterFirstDraftProgress: true });
  assert.equal(response.status, 403);
  assert.equal((await db.doc(`Invoices/${invoiceId}`).get()).exists, false);
  assert.equal((await read(tenant, `Invoices/${invoiceId}`)).status, 403);
  assert.equal((await db.doc(`ContractBillingSummaries/${contractId}`).get()).data().unpaid_invoice_count, 0);
});
test('Client SDK cannot issue REGULAR or FINAL_SETTLEMENT invoices directly', async () => {
  await clearInvoiceAndLines();
  for (const writes of [validInvoiceWrites(owner), finalSettlementWrites(owner)]) {
    assert.equal((await commit(owner, writes)).status, 403);
    assert.equal((await db.doc(`Invoices/${invoiceId}`).get()).exists, false);
  }
});
test('Manager cannot issue FINAL_SETTLEMENT, including against an Owner source invoice', async () => {
  await clearInvoiceAndLines();
  const priorRegular = invoiceFields(owner);
  delete priorRegular.line_items;
  priorRegular.created_at = new Date('2026-12-01T00:00:00.000Z');
  priorRegular.issued_at = new Date('2026-12-01T00:00:00.000Z');
  await db.doc(`Invoices/${invoiceId}`).set(priorRegular);
  await db.doc(`InvoiceDetails/${invoiceId}_0`).set(
    detailFields(owner, invoiceFields(owner).line_items[0]));

  const attempted = await commit(manager, finalSettlementWrites(manager));
  assert.notEqual(attempted.status, 200,
    'Manager with invoice access must not create a final-settlement invoice');
  await clearInvoiceAndLines();
});

test('billing summary cannot increment unless the matching invoice is issued atomically', async () => {
  await clearInvoiceAndLines();
  const forgedSummaryOnly = update(`ContractBillingSummaries/${contractId}`, {
    unpaid_invoice_count: 1,
    last_operation_type: 'INVOICE_ISSUED',
    last_operation_id: invoiceId,
    last_invoice_id: invoiceId,
    updated_at: new Date(),
  }, ['updated_at']);
  await expectClientDenied(owner, [forgedSummaryOnly], 'summary increment without invoice');
  await clearInvoiceAndLines();
});

test('Owner Client SDK cannot create or mutate invoices; Backend API owns issuance', async () => {
  await clearInvoiceAndLines();
  await expectClientDenied(owner, validInvoiceWrites(owner), 'direct invoice issue');
  await expectClientDenied(owner, [update(`Invoices/${invoiceId}`, { total_amount: int(1) })], 'direct invoice update');
  await expectClientDenied(owner, [create(`InvoiceDetails/${invoiceId}_0`, detailFields(owner, invoiceFields(owner).line_items[0]))], 'direct detail create');
});
test('well-shaped full-month and actual-day snapshots still cannot bypass the Backend', async () => {
  await clearInvoiceAndLines();
  for (const [method, amount] of [['ACTUAL_DAYS', 806451], ['FULL_MONTH', 1000000]]) {
    assert.equal((await commit(owner, partialRentWrites(owner, method, amount))).status, 403);
  }
});
test('Client SDK cannot issue a service invoice even when the catalog source exists', async () => {
  await clearInvoiceAndLines();
  assert.equal((await commit(owner, validInvoiceWrites(owner))).status, 403);
  assert.equal((await db.doc(`Invoices/${invoiceId}`).get()).exists, false);
});
test('Client SDK cannot issue multi-service invoice bundles or forge notifications', async () => {
  await clearInvoiceAndLines();
  const writes = validInvoiceWrites(owner);
  setEmbeddedLines(writes[0].update.fields, [...invoiceFields(owner).line_items,
    line('SERVICE', 'Parking', 1, 10000, 10000, 'tháng', `${invoiceId}_SERVICE_invoice-parking`, { service_id: 'invoice-parking', applied_service_id: 'invoice-parking-application' })]);
  writes.push(notificationFields(owner, 'OWNER', owner.uid), notificationFields(owner, 'TENANT', tenant.uid));
  assert.equal((await commit(owner, writes)).status, 403);
  assert.equal((await db.doc(`Invoices/${invoiceId}`).get()).exists, false);
});
test('Client SDK cannot issue invoices for own or foreign resources regardless of payload', async () => {
  await clearInvoiceAndLines();
  assert.equal((await commit(otherOwner, validInvoiceWrites(owner))).status, 403);
  assert.equal((await commit(owner, validInvoiceWrites(owner))).status, 403);
  assert.equal((await db.doc(`Invoices/${invoiceId}`).get()).exists, false);
});
test('new invoices cannot forge prior cash payment snapshots', async () => {
  for (const field of ['paid_amount', 'remaining_amount', 'last_payment_transaction_id']) {
    await clearInvoiceAndLines();
    try {
      const writes = validInvoiceWrites(owner);
      const parent = writes[0].update.fields;
      parent[field] = field === 'last_payment_transaction_id'
        ? str(`${invoiceId}_forged_payment`)
        : int(field === 'paid_amount' ? 1 : Number(parent.total_amount.integerValue) - 1);
      await expectClientDenied(owner, writes, `forged initial ${field}`);
    } finally {
      await clearInvoiceAndLines();
    }
  }
});

test('rules reject an invoice total that does not equal its detail lines', async () => {
  await clearInvoiceAndLines();
  try {
    const writes = validInvoiceWrites(owner);
    writes[0].update.fields.total_amount = int(1);
    await expectClientDenied(owner, writes, 'mismatched invoice total');
  } finally {
    await clearInvoiceAndLines();
  }
});

test('rules reject omitting either confirmed utility charge from an invoice', async () => {
  for (const omittedType of ['ELECTRICITY', 'WATER']) {
    await clearInvoiceAndLines();
    try {
      const writes = validInvoiceWrites(owner);
      const parent = writes[0].update.fields;
      const retained = invoiceFields(owner).line_items.filter(line =>
        line.fee_type !== omittedType);
      setEmbeddedLines(parent, retained);
      await expectClientDenied(owner, writes, `missing ${omittedType} line`);
    } finally {
      await clearInvoiceAndLines();
    }
  }
});

test('rules reject a duplicate rent line', async () => {
  await clearInvoiceAndLines();
  try {
    const duplicateRent = validInvoiceWrites(owner);
    const parent = duplicateRent[0].update.fields;
    const baseLines = invoiceFields(owner).line_items;
    const duplicate = { ...baseLines[0], invoice_detail_id: `${invoiceId}_RENT_2` };
    setEmbeddedLines(parent, [baseLines[0], duplicate, baseLines[1], baseLines[2]]);
    await expectClientDenied(owner, duplicateRent, 'duplicate rent line');
  } finally {
    await clearInvoiceAndLines();
  }
});

test('rules reject duplicate electricity lines using the same confirmed reading', async () => {
  await clearInvoiceAndLines();
  try {
    const duplicateUtility = validInvoiceWrites(owner);
    const duplicate = line('ELECTRICITY', 'Electricity duplicate', 10, 5000, 50000,
      'kWh', `${invoiceId}_ELECTRICITY`, {
        utility_reading_id: `${roomId}_202612_ELECTRICITY`,
        utility_rate_id: 'invoice-electricity-rate', previous_reading: 90,
        current_reading: 100,
      });
    const parent = duplicateUtility[0].update.fields;
    const baseLines = invoiceFields(owner).line_items;
    const duplicateWithId = { ...duplicate, invoice_detail_id: `${invoiceId}_ELECTRICITY_DUP` };
    const nextLines = [baseLines[0], baseLines[1], duplicateWithId, baseLines[2]];
    setEmbeddedLines(parent, nextLines);
    await expectClientDenied(owner, duplicateUtility, 'duplicate electricity line');
  } finally {
    await clearInvoiceAndLines();
  }
});

test('Client SDK is denied all nine electricity/water method combinations', async () => {
  const base = invoiceFields(owner).line_items;
  for (const electricity of ['BY_KWH', 'BY_PERSON', 'FIXED_PER_ROOM']) {
    for (const water of ['BY_M3', 'BY_PERSON', 'FIXED_PER_ROOM']) {
      await clearInvoiceAndLines();
      const writes = invoiceWritesWithLines(owner, structuredClone(base), { electricity, water });
      assert.equal((await commit(owner, writes)).status, 403, `${electricity}/${water}`);
    }
  }
});
test('Client SDK cannot write invoice-only direct utility prices for any of nine combinations', async () => {
  const base = invoiceFields(owner).line_items;
  for (const electricity of ['BY_KWH', 'BY_PERSON', 'FIXED_PER_ROOM']) {
    for (const water of ['BY_M3', 'BY_PERSON', 'FIXED_PER_ROOM']) {
      await clearInvoiceAndLines();
      assert.equal((await commit(owner, invoiceWritesWithLines(owner, structuredClone(base), { electricity, water }))).status, 403);
    }
  }
});
test('Manager Client SDK cannot issue any of the nine invoice utility combinations directly', async () => {
  const base = invoiceFields(owner).line_items;
  await db.doc(`ManagerAssignments/${manager.uid}`).set({ owner_id: owner.uid, manager_id: manager.uid,
    status: 'ACTIVE', account_status: 'ACTIVE', property_ids: [propertyId], permissions: ['bills'] });
  await db.doc(`ManagerAssignments/${manager.uid}/properties/${propertyId}`).set({ owner_id: owner.uid, property_id: propertyId });
  for (const electricity of ['BY_KWH', 'BY_PERSON', 'FIXED_PER_ROOM']) {
    for (const water of ['BY_M3', 'BY_PERSON', 'FIXED_PER_ROOM']) {
      await clearInvoiceAndLines();
      assert.equal((await commit(manager, invoiceWritesWithLines(owner, structuredClone(base), { electricity, water }))).status, 403);
    }
  }
});
test('Client SDK cannot write invoice surcharge or discount snapshots directly', async () => {
  const lines = [...structuredClone(invoiceFields(owner).line_items),
    manualLine('Phí vệ sinh', 100000, 100000, `${invoiceId}_ADJUSTMENT_0`, 'SURCHARGE'),
    manualLine('Ưu đãi', 300000, -300000, `${invoiceId}_ADJUSTMENT_1`, 'DISCOUNT')];
  assert.equal((await commit(owner, invoiceWritesWithLines(owner, lines))).status, 403);
});
test('Manager Client SDK cannot write surcharge or discount invoices directly', async () => {
  await db.doc(`ManagerAssignments/${manager.uid}`).set({ owner_id: owner.uid, manager_id: manager.uid,
    status: 'ACTIVE', account_status: 'ACTIVE', property_ids: [propertyId], permissions: ['bills'] });
  await db.doc(`ManagerAssignments/${manager.uid}/properties/${propertyId}`).set({ owner_id: owner.uid, property_id: propertyId });
  const lineItem = manualLine('Phí vệ sinh', 50000, 50000, `${invoiceId}_ADJUSTMENT_0`, 'SURCHARGE');
  assert.equal((await commit(manager, invoiceWritesWithLines(owner, [...structuredClone(invoiceFields(owner).line_items), lineItem]))).status, 403);
});
test('bills-only Manager can read scoped utility readings but cannot read another property or write readings', async () => {
  await db.doc(`ManagerAssignments/${manager.uid}`).set({
    owner_id: owner.uid,
    manager_id: manager.uid,
    status: 'ACTIVE',
    account_status: 'ACTIVE',
    property_ids: [propertyId],
    permissions: ['bills'],
  });
  await db.doc(`ManagerAssignments/${manager.uid}/properties/${propertyId}`).set({
    owner_id: owner.uid,
    property_id: propertyId,
  });
  await db.doc('UtilityReadings/invoice-other-reading').set({
    room_id: 'invoice-other-room',
    property_id: 'invoice-other-home',
    billing_period: '12/2026',
    utility_type: 'ELECTRICITY',
    reading_status: 'CONFIRMED',
    previous_reading: 0,
    current_reading: 1,
  });

  const ownReading = await read(manager, `UtilityReadings/${roomId}_202612_ELECTRICITY`);
  assert.equal(ownReading.status, 200, await ownReading.text());
  const scopedQuery = await runQuery(
    manager, 'UtilityReadings', 'property_id', propertyId, 'room_id', roomId,
  );
  assert.equal(scopedQuery.status, 200, await scopedQuery.text());

  const otherReading = await read(manager, 'UtilityReadings/invoice-other-reading');
  assert.equal(otherReading.status, 403);

  const deniedWrite = await commit(manager, [create(
    `UtilityReadings/${roomId}_202701_ELECTRICITY`, {
      room_id: str(roomId), property_id: str(propertyId), utility_type: str('ELECTRICITY'),
      billing_period: str('01/2027'), period_month: str('01'), period_year: str('2027'),
      period_start: new Date('2027-01-01T00:00:00.000Z'), unit: str('kWh'),
      previous_reading: int(100), current_reading: int(110), reading_status: str('CONFIRMED'),
      recorded_by: str(manager.uid), confirmed_by: str(manager.uid),
    }, ['recorded_at', 'confirmed_at']),
  ]);
  assert.equal(deniedWrite.status, 403);

  await db.doc(`ManagerAssignments/${manager.uid}`).update({ permissions: [] });
  const revokedReading = await read(manager, `UtilityReadings/${roomId}_202612_ELECTRICITY`);
  assert.equal(revokedReading.status, 403);
  await db.doc(`ManagerAssignments/${manager.uid}`).update({ permissions: ['bills'] });
  await db.doc('UtilityReadings/invoice-other-reading').delete();
});

test('rules reject forged invoice owner, room, contract, and tenant references', async () => {
  const mutations = [
    ['owner_id', fields => { fields.owner_id = str(otherOwner.uid); }],
    ['room_id', fields => { fields.room_id = str('invoice-other-room'); }],
    ['contract_id', fields => { fields.contract_id = str('forged-contract'); }],
    ['tenant_id', fields => { fields.tenant_id = str('forged-tenant'); }],
    ['created_by', fields => { fields.created_by = str(otherOwner.uid); }],
  ];
  for (const [field, mutate] of mutations) {
    await clearInvoiceAndLines();
    try {
      const writes = validInvoiceWrites(owner);
      mutate(writes[0].update.fields);
      await expectClientDenied(owner, writes, `forged ${field}`);
    } finally {
      await clearInvoiceAndLines();
    }
  }
});

test('rules reject forged utility readings and service rates', async () => {
  await clearInvoiceAndLines();
  try {
    const wrongReading = validInvoiceWrites(owner);
    setEmbeddedLineField(wrongReading[0].update.fields, 1, 'previous_reading', 99);
    setEmbeddedLineField(wrongReading[0].update.fields, 1, 'quantity', 1);
    setEmbeddedLineField(wrongReading[0].update.fields, 1, 'amount', 5000);
    await expectClientDenied(owner, wrongReading, 'forged meter snapshot');

    const wrongUtilityRate = validInvoiceWrites(owner);
    setEmbeddedLineField(wrongUtilityRate[0].update.fields, 1, 'unit_price', 5001);
    setEmbeddedLineField(wrongUtilityRate[0].update.fields, 1, 'amount', 50010);
    wrongUtilityRate[0].update.fields.total_amount = int(1070010);
    await expectClientDenied(owner, wrongUtilityRate, 'forged utility rate');

    const wrongServiceRate = validInvoiceWrites(owner);
    setEmbeddedLineField(wrongServiceRate[0].update.fields, 3, 'unit_price', 1);
    setEmbeddedLineField(wrongServiceRate[0].update.fields, 3, 'amount', 1);
    wrongServiceRate[0].update.fields.total_amount = int(1080001);
    await expectClientDenied(owner, wrongServiceRate, 'forged applied service price');
  } finally {
    await clearInvoiceAndLines();
  }
});

test('Client SDK cannot create late, orphaned, edited, or deleted invoice details', async () => {
  await clearInvoiceAndLines();
  await expectClientDenied(owner, validInvoiceWrites(owner), 'direct issuance');
  await expectClientDenied(owner, [create(`InvoiceDetails/${invoiceId}_ORPHAN`, detailFields(owner, invoiceFields(owner).line_items[0]))], 'orphan detail');
  await expectClientDenied(owner, [update(`Invoices/${invoiceId}`, { total_amount: int(1) })], 'invoice edit');
  await expectClientDenied(owner, [remove(`Invoices/${invoiceId}`)], 'invoice delete');
  await expectClientDenied(owner, [update(`InvoiceDetails/${invoiceId}_0`, { amount: int(1) })], 'detail edit');
  await expectClientDenied(owner, [remove(`InvoiceDetails/${invoiceId}_0`)], 'detail delete');
});
test('Client SDK cannot delete or recreate invoices; Backend deletion API is the only write path', async () => {
  await clearInvoiceAndLines();
  assert.equal((await commit(owner, validInvoiceWrites(owner))).status, 403);
  await expectClientDenied(owner, [remove(`Invoices/${invoiceId}`)], 'direct invoice deletion');
  await expectClientDenied(owner, [create(`InvoiceDeletionAuditPointers/${invoiceId}`, { invoice_id: invoiceId })], 'forged deletion audit');
});
test('Client SDK deletion is denied to every role', async () => {
  for (const user of [owner, otherOwner, manager, tenant]) {
    assert.equal((await commit(user, [remove(`Invoices/${invoiceId}`)])).status, 403);
  }
});
test('Client SDK cannot race direct invoice deletion and payment writes', async () => {
  const paymentId = `${invoiceId}_bypass_payment`;
  const paymentWrite = create(`PaymentTransactions/${paymentId}`, {
    transaction_id: paymentId, invoice_id: invoiceId, contract_id: contractId,
    tenant_id: tenantId, tenant_user_id: tenant.uid, owner_id: owner.uid,
    property_id: propertyId, room_id: roomId, billing_period: '12/2026',
    amount: 1, payment_method: 'CASH', transaction_status: 'SUCCESS',
    confirmed_by: owner.uid, paid_at: new Date(), note: 'bypass',
  }, ['confirmed_at', 'created_at']);
  await expectClientDenied(owner, [paymentWrite], 'direct payment');
  await expectClientDenied(owner, [remove(`Invoices/${invoiceId}`)], 'direct delete');
});
test('rules reject orphan details and client PaymentTransactions writes for every role', async () => {
  await clearInvoiceAndLines();
  try {
    await expectClientDenied(
      owner,
      [create(`InvoiceDetails/${invoiceId}_0`, detailFields(owner, invoiceFields(owner).line_items[0]))],
      'orphan detail',
    );
    const transactionPath = `PaymentTransactions/${invoiceId}_payment`;
    const transactionData = {
      transaction_id: `${invoiceId}_payment`, invoice_id: invoiceId,
      amount: 1000000, created_by: owner.uid,
    };
    for (const user of [owner, otherOwner, tenant, manager]) {
      await expectClientDenied(
        user,
        [create(transactionPath, transactionData)],
        `PaymentTransactions create for ${user.uid}`,
      );
    }
  } finally {
    await clearInvoiceAndLines();
  }
});

test('Client SDK cannot record cash payments; Backend API owns atomic payment writes', async () => {
  const paymentId = `${invoiceId}_direct_payment`;
  await expectClientDenied(owner, [create(`PaymentTransactions/${paymentId}`, {
    transaction_id: paymentId, invoice_id: invoiceId, contract_id: contractId,
    tenant_id: tenantId, tenant_user_id: tenant.uid, owner_id: owner.uid,
    property_id: propertyId, room_id: roomId, billing_period: '12/2026',
    amount: 1, payment_method: 'CASH', transaction_status: 'SUCCESS',
    confirmed_by: owner.uid, paid_at: new Date(), note: 'bypass',
  }, ['confirmed_at', 'created_at'])], 'direct payment creation');
});
test('clients cannot create or change UtilityReadings, including confirmed readings', async () => {
  const path = 'UtilityReadings/client-forged-reading';
  const forged = {
    room_id: roomId, property_id: propertyId, billing_period: '12/2026',
    utility_type: 'ELECTRICITY', reading_status: 'CONFIRMED',
    previous_reading: 0, current_reading: 999999,
  };
  await expectClientDenied(owner, [create(path, forged)], 'create utility reading');
  await expectClientDenied(
    owner,
    [update(`UtilityReadings/${roomId}_202612_ELECTRICITY`, { current_reading: int(999999) })],
    'change confirmed utility reading',
  );
});
