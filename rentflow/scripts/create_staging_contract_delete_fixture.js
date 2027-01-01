'use strict';

// Creates an isolated Staging-only historical lease plus a newer lease in the
// same room. The linked historical Tenant and paid ledger are existing records;
// only new business fixtures are created.
const path = require('node:path');
const { createRequire } = require('node:module');
const admin = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = admin('firebase-admin/app');
const { getFirestore } = admin('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const ownerEmail = process.env.RENTFLOW_STAGING_CONTRACT_OWNER_EMAIL;
if (projectId !== 'rentflow-staging-2026' ||
    process.env.RENTFLOW_STAGING_CONTRACT_FIXTURE !== projectId ||
    process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    ownerEmail !== 'owner.rfstg@rentflow.invalid') {
  throw new Error('Refusing fixture creation outside explicitly selected Staging.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const db = getFirestore(app);
  const owners = await db.collection('Users').where('email', '==', ownerEmail).get();
  const ownerDocs = owners.docs.filter((doc) => doc.get('role') === 'OWNER' && doc.get('account_status') === 'ACTIVE');
  if (ownerDocs.length !== 1) throw new Error('Could not resolve one active Staging Owner profile.');
  const ownerUid = ownerDocs[0].get('firebase_uid');
  if (typeof ownerUid !== 'string' || !ownerUid || ownerUid.includes('/')) throw new Error('Invalid Owner UID mapping.');
  const ownerMapping = await db.doc(`AuthUidMappings/${ownerUid}`).get();
  if (!ownerMapping.exists || ownerMapping.get('user_document_id') !== ownerDocs[0].id) throw new Error('Owner Auth mapping mismatch.');

  const profiles = await db.collection('Tenants').where('owner_id', '==', ownerUid).get();
  let linkedTenant;
  for (const profile of profiles.docs) {
    const userDocId = profile.get('user_id');
    if (profile.get('link_status') !== 'LINKED' || typeof userDocId !== 'string') continue;
    const user = await db.doc(`Users/${userDocId}`).get();
    if (user.exists && user.get('role') === 'TENANT' && user.get('account_status') === 'ACTIVE') {
      linkedTenant = { profileId: profile.id, userDocId, name: profile.get('full_name') || 'Tenant Staging' };
      break;
    }
  }
  if (!linkedTenant) throw new Error('No linked Staging Tenant profile is available for history validation.');

  const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const ids = {
    propertyId: `rfstg_contract_delete_property_${suffix}`,
    roomId: `rfstg_contract_delete_room_${suffix}`,
    historicalContractId: `rfstg_contract_delete_history_${suffix}`,
    activeContractId: `rfstg_contract_delete_replacement_${suffix}`,
    replacementTenantId: `rfstg_contract_delete_tenant_${suffix}`,
    invoiceId: `rfstg_contract_delete_invoice_${suffix}`,
    invoiceDetailId: `rfstg_contract_delete_invoice_detail_${suffix}`,
    paymentId: `rfstg_contract_delete_payment_${suffix}`,
    linkedTenantId: linkedTenant.profileId,
    linkedTenantUserDocumentId: linkedTenant.userDocId,
    ownerUid,
  };
  const refs = [
    db.doc(`Properties/${ids.propertyId}`), db.doc(`Rooms/${ids.roomId}`),
    db.doc(`Contracts/${ids.historicalContractId}`), db.doc(`Contracts/${ids.activeContractId}`),
    db.doc(`Tenants/${ids.replacementTenantId}`), db.doc(`ContractRoomLocks/${ids.roomId}`),
    db.doc(`ContractBillingSummaries/${ids.historicalContractId}`),
    db.doc(`ContractBillingSummaries/${ids.activeContractId}`),
    db.doc(`Invoices/${ids.invoiceId}`), db.doc(`InvoiceDetails/${ids.invoiceDetailId}`),
    db.doc(`PaymentTransactions/${ids.paymentId}`),
  ];
  if ((await Promise.all(refs.map((ref) => ref.get()))).some((snapshot) => snapshot.exists)) {
    throw new Error('Generated Staging fixture ID collision.');
  }
  const now = new Date();
  const ended = new Date(now.getTime() - 2 * 86400000);
  const activeEnd = new Date(now.getTime() + 180 * 86400000);
  const total = 350000;
  const batch = db.batch();
  batch.create(refs[0], {
    owner_id: ownerUid, property_name: `Lifecycle contract ${suffix}`,
    address: 'Staging only', property_status: 'ACTIVE', created_at: now, updated_at: now,
  });
  batch.create(refs[1], {
    property_id: ids.propertyId, room_number: 'A1', room_status: 'OCCUPIED',
    base_rent: 6500000, area: 24, note: '', created_at: now, updated_at: now,
  });
  batch.create(refs[2], {
    contract_id: ids.historicalContractId, owner_id: ownerUid, property_id: ids.propertyId,
    room_id: ids.roomId, tenant_id: linkedTenant.profileId,
    representative_tenant_id: linkedTenant.profileId, contract_status: 'ENDED',
    start_date: new Date(now.getTime() - 90 * 86400000), move_in_date: new Date(now.getTime() - 90 * 86400000),
    end_date: ended, move_out_date: ended, monthly_rent: 6500000, deposit_amount: 0,
    termination_reason: 'Fixture lịch sử Staging', terminated_at: ended, terminated_by: ownerUid,
    deposit_settlement: { deposit_received_amount: 0, deduction_amount: 0, deduction_reason: '',
      refund_amount: 0, refund_confirmed: false, confirmed_by: ownerUid, confirmed_at: ended },
    created_by: ownerUid, created_at: ended, signed_at: ended, updated_at: ended,
  });
  batch.create(refs[3], {
    contract_id: ids.activeContractId, owner_id: ownerUid, property_id: ids.propertyId,
    room_id: ids.roomId, tenant_id: ids.replacementTenantId,
    representative_tenant_id: ids.replacementTenantId, contract_status: 'ACTIVE',
    start_date: now, move_in_date: now, end_date: activeEnd, move_out_date: null,
    monthly_rent: 6600000, deposit_amount: 0, created_by: ownerUid,
    created_at: now, signed_at: now, updated_at: now,
  });
  batch.create(refs[4], {
    tenant_id: ids.replacementTenantId, owner_id: ownerUid, user_id: null,
    link_status: 'UNLINKED', profile_status: 'ACTIVE',
    full_name: `Replacement fixture ${suffix}`, phone_number: '', email: '',
    created_at: now, updated_at: now,
  });
  batch.create(refs[5], {
    owner_id: ownerUid, property_id: ids.propertyId, room_id: ids.roomId,
    contract_id: ids.activeContractId, updated_at: now,
  });
  batch.create(refs[6], {
    contract_id: ids.historicalContractId, owner_id: ownerUid,
    unpaid_invoice_count: 0, initialized: true, schema_version: 2, updated_at: now,
    last_operation_type: 'STAGING_FIXTURE', last_operation_id: ids.historicalContractId,
    last_invoice_id: ids.invoiceId,
  });
  batch.create(refs[7], {
    contract_id: ids.activeContractId, owner_id: ownerUid,
    unpaid_invoice_count: 0, initialized: true, schema_version: 2,
    updated_at: now, last_operation_type: 'STAGING_FIXTURE',
    last_operation_id: ids.activeContractId, last_invoice_id: null,
  });
  batch.create(refs[8], {
    invoice_id: ids.invoiceId, invoice_type: 'REGULAR', invoice_status: 'PAID',
    owner_id: ownerUid, property_id: ids.propertyId, room_id: ids.roomId,
    tenant_id: linkedTenant.profileId, tenant_user_id: linkedTenant.userDocId,
    contract_id: ids.historicalContractId, billing_period: '12/2026', issued_at: ended,
    total_amount: total, paid_amount: total, remaining_amount: 0,
  });
  batch.create(refs[9], {
    invoice_detail_id: ids.invoiceDetailId, invoice_id: ids.invoiceId,
    contract_id: ids.historicalContractId, owner_id: ownerUid, property_id: ids.propertyId,
    room_id: ids.roomId, tenant_id: linkedTenant.profileId, tenant_user_id: linkedTenant.userDocId,
    billing_period: '12/2026', fee_type: 'RENT', name: 'Phí kiểm thử Staging',
    quantity: 1, unit_price: total, amount: total, created_at: ended,
  });
  batch.create(refs[10], {
    transaction_id: ids.paymentId, invoice_id: ids.invoiceId,
    contract_id: ids.historicalContractId, owner_id: ownerUid, property_id: ids.propertyId,
    room_id: ids.roomId, tenant_id: linkedTenant.profileId, billing_period: '12/2026',
    amount: total, transaction_status: 'SUCCESS', payment_method: 'CASH',
    confirmed_by: ownerUid, payment_time: ended, created_at: ended,
  });
  await batch.commit();
  process.stdout.write(`${JSON.stringify(ids)}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging contract fixture failed: ${error.code || error.message}\n`);
  process.exitCode = 1;
});
