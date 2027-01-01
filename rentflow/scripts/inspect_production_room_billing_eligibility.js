'use strict';

// Read-only, narrowly scoped Production diagnostic. Prints IDs and billing
// eligibility fields only; never prints Tenant names, phone numbers or tokens.
const path = require('node:path');
const { createRequire } = require('node:module');
const backendRequire = createRequire(path.resolve(__dirname, '../backend/package.json'));
const { initializeApp, applicationDefault } = backendRequire('firebase-admin/app');
const { getFirestore } = backendRequire('firebase-admin/firestore');
const projectId = process.env.FIREBASE_PROJECT_ID;
const roomCode = process.env.ROOM_CODE || 'P301';
if (projectId !== 'rentflow-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.GCLOUD_PROJECT &&
    process.env.GCLOUD_PROJECT !== projectId) {
  throw new Error('Production read-only diagnostic guard failed.');
}

function date(value) {
  return value?.toDate instanceof Function ? value.toDate().toISOString() : null;
}
function safeString(value) { return typeof value === 'string' ? value : null; }

async function main() {
  initializeApp({ credential: applicationDefault(), projectId });
  const db = getFirestore();
  const rooms = await db.collection('Rooms').where('room_number', '==', roomCode).get();
  const output = { projectId, roomCode, observedAt: new Date().toISOString(), matches: [] };
  for (const roomDoc of rooms.docs) {
    const room = roomDoc.data();
    const propertyId = safeString(room.property_id);
    const ownerId = safeString(room.owner_id);
    const propertyDoc = propertyId ? await db.collection('Properties').doc(propertyId).get() : null;
    const property = propertyDoc?.data() || null;
    const contractsSnap = await db.collection('Contracts').where('room_id', '==', roomDoc.id).get();
    const contracts = [];
    for (const contractDoc of contractsSnap.docs) {
      const c = contractDoc.data();
      const tenantId = safeString(c.tenant_id);
      const tenantDoc = tenantId ? await db.collection('Tenants').doc(tenantId).get() : null;
      const tenant = tenantDoc?.data() || null;
      const summaryDoc = await db.collection('ContractBillingSummaries').doc(contractDoc.id).get();
      contracts.push({
        documentId: contractDoc.id,
        contract_id: safeString(c.contract_id),
        owner_id: safeString(c.owner_id),
        property_id: safeString(c.property_id),
        room_id: safeString(c.room_id),
        tenant_id: tenantId,
        representative_tenant_id: safeString(c.representative_tenant_id),
        contract_status: safeString(c.contract_status),
        start_date: date(c.start_date), end_date: date(c.end_date),
        move_out_date: date(c.move_out_date),
        monthly_rent: Number.isInteger(c.monthly_rent) ? c.monthly_rent : null,
        tenantProfileExists: Boolean(tenantDoc?.exists),
        tenantOwnerMatches: Boolean(tenant && tenant.owner_id === c.owner_id),
        tenantUserFieldPresent: Boolean(tenant && Object.hasOwn(tenant, 'user_id')),
        tenantUserLinked: Boolean(tenant?.link_status === 'LINKED' && typeof tenant.user_id === 'string' && tenant.user_id),
        tenantLinkStatus: safeString(tenant?.link_status),
        summary: summaryDoc?.exists ? {
          exists: true, owner_id: safeString(summaryDoc.get('owner_id')),
          initialized: summaryDoc.get('initialized') === true,
          unpaid_invoice_count: Number.isInteger(summaryDoc.get('unpaid_invoice_count'))
            ? summaryDoc.get('unpaid_invoice_count') : null,
          last_billing_period: safeString(summaryDoc.get('last_billing_period')),
        } : { exists: false },
      });
    }
    const lockDoc = await db.collection('ContractRoomLocks').doc(roomDoc.id).get();
    const invoicesSnap = await db.collection('Invoices').where('room_id', '==', roomDoc.id).get();
    output.matches.push({
      roomDocumentId: roomDoc.id,
      room: {
        room_number: safeString(room.room_number), room_status: safeString(room.room_status),
        owner_id: ownerId, property_id: propertyId,
        archived_at_present: Object.hasOwn(room, 'archived_at') && room.archived_at != null,
        archived_at: date(room.archived_at),
      },
      property: property ? {
        documentId: propertyDoc.id,
        owner_id: safeString(property.owner_id),
        property_status: safeString(property.property_status),
        status: safeString(property.status),
        archived_at_present: Object.hasOwn(property, 'archived_at') && property.archived_at != null,
        archived_at: date(property.archived_at),
      } : null,
      lock: lockDoc.exists ? {
        documentId: lockDoc.id, owner_id: safeString(lockDoc.get('owner_id')),
        property_id: safeString(lockDoc.get('property_id')),
        room_id: safeString(lockDoc.get('room_id')),
        contract_id: safeString(lockDoc.get('contract_id')),
      } : null,
      contracts,
      invoices: await Promise.all(invoicesSnap.docs.map(async (doc) => {
        const invoice = doc.data();
        const details = await db.collection('InvoiceDetails')
          .where('invoice_id', '==', doc.id).get();
        return { documentId: doc.id, invoice_id: safeString(invoice.invoice_id),
          owner_id: safeString(invoice.owner_id), property_id: safeString(invoice.property_id),
          room_id: safeString(invoice.room_id), contract_id: safeString(invoice.contract_id),
          tenant_id: safeString(invoice.tenant_id), invoice_status: safeString(invoice.invoice_status),
          billing_period: safeString(invoice.billing_period),
          invoice_type: safeString(invoice.invoice_type),
          total_amount: Number.isInteger(invoice.total_amount) ? invoice.total_amount : null,
          paid_amount: Number.isInteger(invoice.paid_amount) ? invoice.paid_amount : null,
          remaining_amount: Number.isInteger(invoice.remaining_amount) ? invoice.remaining_amount : null,
          monthly_rent_snapshot: Number.isInteger(invoice.monthly_rent_snapshot) ? invoice.monthly_rent_snapshot : null,
          rent_days: Number.isInteger(invoice.rent_days) ? invoice.rent_days : null,
          rent_period_days: Number.isInteger(invoice.rent_period_days) ? invoice.rent_period_days : null,
          rent_start_date: date(invoice.rent_start_date), rent_end_date: date(invoice.rent_end_date),
          detailRows: details.docs.map((detail) => {
            const line = detail.data();
            return { documentId: detail.id, fee_type: safeString(line.fee_type),
              description: safeString(line.description), amount: Number.isInteger(line.amount) ? line.amount : null,
              quantity: Number.isInteger(line.quantity) ? line.quantity : null,
              unit_price: Number.isInteger(line.unit_price) ? line.unit_price : null };
          }) };
      })),
    });
  }
  process.stdout.write(JSON.stringify(output, null, 2) + '\n');
}
main().catch((error) => {
  process.stderr.write(`Read-only Production room check failed: ${error.code || error.name || 'unknown'}\n`);
  process.exitCode = 1;
});
