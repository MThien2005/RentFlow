'use strict';

// Synthetic fixture for the isolated Firebase Staging project only.
// This script deliberately refuses Emulator and Production targets.
const { createRequire } = require('node:module');
const path = require('node:path');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_SEED !== 'rentflow-staging-2026') {
  throw new Error('Refusing seed: explicitly target rentflow-staging-2026 with RENTFLOW_STAGING_SEED.');
}
const password = process.env.RENTFLOW_STAGING_DEMO_PASSWORD;
if (typeof password !== 'string' || password.length < 16) {
  throw new Error('Set a private staging-only password of at least 16 characters.');
}

const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
if (app.options.projectId !== projectId) throw new Error('Firebase Admin app targets a different project.');
const auth = getAuth(app);
const db = getFirestore(app);
const ids = {
  owner: 'rfstg_owner_demo_01',
  manager: 'rfstg_manager_demo_01',
  tenant: 'rfstg_tenant_demo_01',
  ownerUser: 'rfstg_owner_user_01',
  managerUser: 'rfstg_manager_user_01',
  tenantUser: 'rfstg_tenant_user_01',
  property: 'rfstg_property_01',
  tenantProfile: 'rfstg_tenant_profile_01',
};
const now = new Date();

async function provisionUser(uid, email, fullName) {
  try {
    await auth.createUser({ uid, email, password, displayName: fullName, emailVerified: true });
  } catch (error) {
    if (error.code !== 'auth/uid-already-exists' && error.code !== 'auth/email-already-exists') throw error;
    await auth.updateUser(uid, { email, password, displayName: fullName, emailVerified: true, disabled: false });
  }
}

async function main() {
  const identities = [
    [ids.owner, ids.ownerUser, 'owner', 'Staging Owner'],
    [ids.manager, ids.managerUser, 'manager', 'Staging Manager'],
    [ids.tenant, ids.tenantUser, 'tenant', 'Staging Tenant'],
  ];
  for (const [uid, userDocumentId, role, name] of identities) {
    const email = `${role}.rfstg@rentflow.invalid`;
    await provisionUser(uid, email, name);
    await db.doc(`Users/${userDocumentId}`).set({
      user_id: `business-${uid}`, firebase_uid: uid, email,
      full_name: name, phone_number: '', role: role.toUpperCase(),
      account_status: 'ACTIVE', owner_id: role === 'owner' ? uid : ids.owner,
      created_at: now, updated_at: now,
    });
    await db.doc(`AuthUidMappings/${uid}`).set({
      user_id: `business-${uid}`, user_document_id: userDocumentId, created_at: now,
    });
  }

  await db.doc(`Properties/${ids.property}`).set({
    owner_id: ids.owner, property_name: 'RentFlow Staging Demo',
    address: 'Địa chỉ giả lập — Staging', property_status: 'ACTIVE',
    created_at: now, updated_at: now,
  });
  await db.doc(`Tenants/${ids.tenantProfile}`).set({
    tenant_id: ids.tenantProfile, owner_id: ids.owner,
    user_id: ids.tenantUser, link_status: 'LINKED',
    full_name: 'Staging Tenant', email: 'tenant.rfstg@rentflow.invalid',
    phone_number: '',
  });

  await db.doc(`ManagerAssignments/${ids.manager}`).set({
    owner_id: ids.owner, firebase_uid: ids.manager,
    user_id: `business-${ids.manager}`, email: 'manager.rfstg@rentflow.invalid',
    full_name: 'Staging Manager', property_ids: [ids.property],
    permissions: ['bills'], status: 'ACTIVE', account_status: 'ACTIVE',
  });
  await db.doc(`ManagerAssignments/${ids.manager}/properties/${ids.property}`).set({
    owner_id: ids.owner, property_id: ids.property,
  });

  const scenarios = [
    { suffix: 'no_invoice', room: 'D01', contract: 'rfstg_contract_no_invoice', invoice: null },
    { suffix: 'paid', room: 'D02', contract: 'rfstg_contract_paid', invoice: 'rfstg_invoice_paid' },
    { suffix: 'unpaid', room: 'D03', contract: 'rfstg_contract_unpaid', invoice: 'rfstg_invoice_unpaid' },
  ];
  for (const scenario of scenarios) {
    const roomId = `rfstg_room_${scenario.suffix}`;
    await db.doc(`Rooms/${roomId}`).set({
      property_id: ids.property, room_number: scenario.room,
      room_status: 'OCCUPIED', base_rent: 6500000, area: 24,
      note: '', updated_at: now,
    });
    await db.doc(`Contracts/${scenario.contract}`).set({
      contract_id: scenario.contract, owner_id: ids.owner,
      property_id: ids.property, room_id: roomId, tenant_id: ids.tenantProfile,
      representative_tenant_id: ids.tenantProfile, contract_status: 'ACTIVE',
      start_date: new Date('2026-01-01T00:00:00.000Z'),
      move_in_date: new Date('2026-01-01T00:00:00.000Z'),
      end_date: new Date('2027-12-31T00:00:00.000Z'), move_out_date: null,
      monthly_rent: 6500000, deposit_amount: 2000000, note: 'Synthetic staging fixture',
      created_by: ids.owner, created_at: now, signed_at: now, updated_at: now,
    });
    await db.doc(`ContractRoomLocks/${roomId}`).set({
      owner_id: ids.owner, property_id: ids.property, room_id: roomId,
      contract_id: scenario.contract, updated_at: now,
    });
    // Reset only this fixed synthetic Staging contract's migration artifacts.
    await db.doc(`ContractBillingSummaries/${scenario.contract}`).delete().catch(() => {});
    await db.doc(`ContractBillingMigrationLocks/${scenario.contract}`).delete().catch(() => {});
    if (!scenario.invoice) continue;

    const paid = scenario.suffix === 'paid';
    const total = paid ? 6500000 : 120000;
    const status = paid ? 'PAID' : 'UNPAID';
    await db.doc(`Invoices/${scenario.invoice}`).set({
      invoice_id: scenario.invoice, invoice_type: 'REGULAR',
      owner_id: ids.owner, property_id: ids.property, room_id: roomId,
      tenant_id: ids.tenantProfile, tenant_user_id: ids.tenantUser,
      contract_id: scenario.contract, billing_period: '12/2026', issued_at: now,
      due_date: new Date('2027-01-05T00:00:00.000Z'), total_amount: total,
      paid_amount: paid ? total : 0, remaining_amount: paid ? 0 : total,
      invoice_status: status,
    });
    await db.doc(`InvoiceDetails/${scenario.invoice}_0`).set({
      invoice_detail_id: `${scenario.invoice}_0`, invoice_id: scenario.invoice,
      contract_id: scenario.contract, owner_id: ids.owner,
      property_id: ids.property, room_id: roomId, tenant_id: ids.tenantProfile,
      tenant_user_id: ids.tenantUser, billing_period: '12/2026',
      fee_type: 'RENT', name: paid ? 'Tiền thuê' : 'Phí staging',
      quantity: 1, unit_price: total, amount: total, created_at: now,
    });
    if (paid) {
      const paymentId = 'rfstg_payment_paid';
      await db.doc(`PaymentTransactions/${paymentId}`).set({
        transaction_id: paymentId, invoice_id: scenario.invoice,
        contract_id: scenario.contract, owner_id: ids.owner,
        property_id: ids.property, room_id: roomId, tenant_id: ids.tenantProfile,
        billing_period: '12/2026', amount: total,
        transaction_status: 'SUCCESS', payment_method: 'CASH',
        confirmed_by: ids.owner, payment_time: now, created_at: now,
      });
    }
  }

  process.stdout.write('Synthetic Staging fixture ready: Owner, bills-only Manager, Tenant, and 3 active contracts; no Production data copied.\n');
}

main().catch(error => {
  process.stderr.write(`Staging seed failed: ${error.code || 'unavailable'}\n`);
  process.exitCode = 1;
});
