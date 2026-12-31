'use strict';

// Creates one isolated notice linked to an existing invoice owned by the
// selected Staging Tenant. The integration acceptance removes only this notice.
const path = require('node:path');
const { createRequire } = require('node:module');
const adminRequire = createRequire(path.resolve('functions/package.json'));
const { initializeApp, getApps, applicationDefault } = adminRequire('firebase-admin/app');
const { getAuth } = adminRequire('firebase-admin/auth');
const { getFirestore, FieldValue } = adminRequire('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT;
const email = process.env.RENTFLOW_STAGING_NOTIFICATION_EMAIL;
if (projectId !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST ||
    process.env.RENTFLOW_STAGING_LIFECYCLE_FIXTURES !== projectId ||
    !['tenant.rfstg@rentflow.invalid', 'tenant.replacement.rfstg@rentflow.invalid'].includes(email)) {
  throw new Error('Refusing fixture creation: explicit Staging Tenant scope is required.');
}

async function main() {
  const app = getApps()[0] || initializeApp({ projectId, credential: applicationDefault() });
  if (app.options.projectId !== projectId) throw new Error('Admin project mismatch.');
  const auth = getAuth(app);
  const db = getFirestore(app);
  const account = await auth.getUserByEmail(email);
  const mapping = await db.doc(`AuthUidMappings/${account.uid}`).get();
  const userId = mapping.get('user_document_id');
  const user = typeof userId === 'string' ? await db.doc(`Users/${userId}`).get() : null;
  if (!user?.exists || user.get('role') !== 'TENANT' || user.get('account_status') !== 'ACTIVE' ||
      user.get('firebase_uid') !== account.uid) throw new Error('Active Tenant mapping could not be verified.');
  const profiles = await db.collection('Tenants').where('user_id', '==', userId)
    .where('link_status', '==', 'LINKED').get();
  let selected;
  for (const profile of profiles.docs) {
    const invoices = await db.collection('Invoices').where('tenant_id', '==', profile.id)
      .where('owner_id', '==', profile.get('owner_id')).limit(1).get();
    if (invoices.empty) continue;
    selected = { profile, invoice: invoices.docs[0] };
    break;
  }
  if (!selected) throw new Error('No linked Staging Tenant profile with an existing invoice.');
  const suffix = `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
  const notificationId = `rf_lifecycle_tenant_notice_${suffix}`;
  const period = selected.invoice.get('billing_period');
  const notice = db.doc(`Notifications/${notificationId}`);
  await notice.create({
    notification_id: notificationId,
    notification_type: 'INVOICE_ISSUED',
    recipient_user_id: userId,
    recipient_role: 'TENANT',
    owner_id: selected.profile.get('owner_id'),
    tenant_id: selected.profile.id,
    invoice_id: selected.invoice.id,
    billing_period: typeof period === 'string' ? period : 'Staging',
    title: `Lifecycle Staging notice ${suffix}`,
    body: 'Thông báo kiểm thử vòng đời Staging.',
    is_read: false,
    read_at: null,
    created_at: FieldValue.serverTimestamp(),
  });
  process.stdout.write(`${JSON.stringify({ notificationId, title: `Lifecycle Staging notice ${suffix}` })}\n`);
}

main().catch((error) => {
  process.stderr.write(`Staging Tenant notification fixture failed: ${error.message}\n`);
  process.exitCode = 1;
});
