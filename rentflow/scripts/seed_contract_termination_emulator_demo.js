'use strict';

// Reusable, Emulator-only fixture for the contract termination demonstration.
// It intentionally refuses to run without both emulators and the demo project.
const path = require('node:path');
const { createRequire } = require('node:module');
const requireAdmin = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps } = requireAdmin('firebase-admin/app');
const { getAuth } = requireAdmin('firebase-admin/auth');
const { getFirestore } = requireAdmin('firebase-admin/firestore');

if (process.env.GCLOUD_PROJECT !== 'demo-rentflow' ||
    !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Refusing to seed: start Auth and Firestore for demo-rentflow first.');
}

const app = getApps()[0] || initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const ownerId = 'demo-termination-owner';
const tenantId = 'demo-termination-tenant';
const propertyId = 'demo-termination-property';
const tenantProfileId = 'demo-termination-tenant-profile';
const now = new Date();
const dates = {
  moveIn: new Date('2025-01-01T00:00:00.000Z'),
  end: new Date('2027-12-31T00:00:00.000Z'),
};

async function provisionAuthUser({ uid, email, password, displayName }) {
  try {
    await auth.createUser({ uid, email, password, displayName, emailVerified: true });
  } catch (error) {
    if (error.code !== 'auth/uid-already-exists') throw error;
    await auth.updateUser(uid, { email, password, displayName, emailVerified: true, disabled: false });
  }
}

function baseContract({ contractId, roomId, depositAmount = 3000000 }) {
  return {
    contract_id: contractId,
    owner_id: ownerId,
    property_id: propertyId,
    room_id: roomId,
    tenant_id: tenantProfileId,
    representative_tenant_id: tenantProfileId,
    contract_status: 'ACTIVE',
    start_date: dates.moveIn,
    move_in_date: dates.moveIn,
    end_date: dates.end,
    move_out_date: null,
    monthly_rent: 6500000,
    deposit_amount: depositAmount,
    note: 'Dữ liệu demo Emulator — không phải dữ liệu Production.',
    created_by: ownerId,
    created_at: now,
    signed_at: dates.moveIn,
    updated_at: now,
  };
}

function summary(contractId, unpaidInvoiceCount) {
  return {
    contract_id: contractId,
    owner_id: ownerId,
    unpaid_invoice_count: unpaidInvoiceCount,
    initialized: true,
    schema_version: 2,
    updated_at: now,
    last_operation_type: 'MIGRATION',
    last_operation_id: `demo-seed-${contractId}`,
    last_invoice_id: '',
  };
}

async function main() {
  const ownerEmail = 'demo-termination-owner@example.invalid';
  const tenantEmail = 'demo-termination-tenant@example.invalid';
  const password = 'Demo-only-RentFlow-42!';
  await provisionAuthUser({ uid: ownerId, email: ownerEmail, password, displayName: 'Demo Owner' });
  await provisionAuthUser({ uid: tenantId, email: tenantEmail, password, displayName: 'Demo Tenant' });

  const batch = db.batch();
  batch.set(db.doc(`Users/${ownerId}`), {
    user_id: ownerId, firebase_uid: ownerId, email: ownerEmail, full_name: 'Demo Owner',
    phone_number: '0900000001', role: 'OWNER', account_status: 'ACTIVE',
  });
  batch.set(db.doc(`Users/${tenantId}`), {
    user_id: tenantId, firebase_uid: tenantId, email: tenantEmail, full_name: 'Demo Tenant',
    phone_number: '0900000002', role: 'TENANT', account_status: 'ACTIVE',
  });
  batch.set(db.doc(`AuthUidMappings/${ownerId}`), { user_id: ownerId, user_document_id: ownerId });
  batch.set(db.doc(`AuthUidMappings/${tenantId}`), { user_id: tenantId, user_document_id: tenantId });
  batch.set(db.doc(`Properties/${propertyId}`), {
    owner_id: ownerId, property_name: 'Nhà trọ Demo', address: 'Địa chỉ Emulator',
    property_status: 'ACTIVE', created_at: now, updated_at: now,
  });
  batch.set(db.doc(`Tenants/${tenantProfileId}`), {
    tenant_id: tenantProfileId, owner_id: ownerId, user_id: tenantId,
    link_status: 'LINKED', full_name: 'Demo Tenant', phone_number: '0900000002',
    email: tenantEmail, created_for_contract_id: 'demo-termination-no-invoice-contract',
  });

  const scenarios = [
    { roomId: 'demo-termination-room-no-invoice', roomNumber: 'D01', contractId: 'demo-termination-no-invoice-contract', unpaid: 0 },
    { roomId: 'demo-termination-room-unpaid', roomNumber: 'D02', contractId: 'demo-termination-unpaid-contract', unpaid: 1 },
    { roomId: 'demo-termination-room-paid-source', roomNumber: 'D03', contractId: 'demo-termination-paid-source-contract', unpaid: 0 },
  ];
  for (const item of scenarios) {
    batch.set(db.doc(`Rooms/${item.roomId}`), {
      property_id: propertyId, room_number: item.roomNumber, floor: 0, area: 28,
      base_rent: 6500000, room_status: 'OCCUPIED', note: '', updated_at: now,
    });
    batch.set(db.doc(`Contracts/${item.contractId}`), baseContract({ contractId: item.contractId, roomId: item.roomId }));
    batch.set(db.doc(`ContractRoomLocks/${item.roomId}`), {
      owner_id: ownerId, property_id: propertyId, room_id: item.roomId,
      contract_id: item.contractId, updated_at: now,
    });
    batch.set(db.doc(`ContractBillingSummaries/${item.contractId}`), summary(item.contractId, item.unpaid));
  }
  batch.set(db.doc('Invoices/demo-termination-unpaid-invoice'), {
    invoice_id: 'demo-termination-unpaid-invoice', invoice_type: 'REGULAR',
    contract_id: 'demo-termination-unpaid-contract', owner_id: ownerId,
    property_id: propertyId, room_id: 'demo-termination-room-unpaid', tenant_id: tenantProfileId,
    tenant_user_id: tenantId, billing_period: '12/2026', issued_at: now,
    due_date: new Date('2027-01-05T00:00:00.000Z'), total_amount: 6500000,
    paid_amount: 0, remaining_amount: 6500000, invoice_status: 'UNPAID',
  });
  batch.set(db.doc('InvoiceDetails/demo-termination-unpaid-invoice_0'), {
    invoice_detail_id: 'demo-termination-unpaid-invoice_0', invoice_id: 'demo-termination-unpaid-invoice',
    contract_id: 'demo-termination-unpaid-contract', owner_id: ownerId, property_id: propertyId,
    room_id: 'demo-termination-room-unpaid', tenant_id: tenantProfileId, tenant_user_id: tenantId,
    billing_period: '12/2026', fee_type: 'RENT', name: 'Tiền thuê phòng',
    quantity: 1, unit_price: 6500000, amount: 6500000, created_at: now,
  });
  batch.set(db.doc('Invoices/demo-termination-paid-source-invoice'), {
    invoice_id: 'demo-termination-paid-source-invoice', invoice_type: 'REGULAR',
    contract_id: 'demo-termination-paid-source-contract', owner_id: ownerId,
    property_id: propertyId, room_id: 'demo-termination-room-paid-source', tenant_id: tenantProfileId,
    tenant_user_id: tenantId, billing_period: '12/2026', issued_at: now,
    due_date: new Date('2027-01-05T00:00:00.000Z'), total_amount: 6500000,
    paid_amount: 6500000, remaining_amount: 0, invoice_status: 'PAID',
  });
  batch.set(db.doc('InvoiceDetails/demo-termination-paid-source-invoice_0'), {
    invoice_detail_id: 'demo-termination-paid-source-invoice_0', invoice_id: 'demo-termination-paid-source-invoice',
    contract_id: 'demo-termination-paid-source-contract', owner_id: ownerId, property_id: propertyId,
    room_id: 'demo-termination-room-paid-source', tenant_id: tenantProfileId, tenant_user_id: tenantId,
    billing_period: '12/2026', fee_type: 'RENT', name: 'Tiền thuê phòng',
    quantity: 1, unit_price: 6500000, amount: 6500000, created_at: now,
  });
  await batch.commit();
  console.log('Emulator demo seeded (idempotent): 3 active contracts, 1 unpaid invoice, 1 paid source invoice.');
  console.log(`Owner sign-in: ${ownerEmail}`);
  console.log(`Tenant sign-in: ${tenantEmail}`);
  console.log('Password: Demo-only-RentFlow-42! (Emulator only)');
}

main().catch(error => {
  console.error('Emulator demo seed failed:', error.message);
  process.exitCode = 1;
});
