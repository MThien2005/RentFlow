'use strict';

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createRequire } = require('node:module');
const requireFunctions = createRequire(require('node:path').resolve('functions/package.json'));
const { initializeApp, deleteApp } = requireFunctions('firebase-admin/app');
const { getAuth } = requireFunctions('firebase-admin/auth');
const { getFirestore, Timestamp } = requireFunctions('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.GCLOUD_PROJECT !== 'demo-rentflow') {
  throw new Error('Tests require the demo-rentflow Firestore and Auth emulators.');
}

const app = initializeApp({ projectId: 'demo-rentflow' });
const auth = getAuth(app);
const db = getFirestore(app);
const root = 'projects/demo-rentflow/databases/(default)/documents';
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${root}`;
const str = stringValue => ({ stringValue });
const ts = value => ({ timestampValue: value.toISOString() });
const now = fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });
const docName = path => `${root}/${path}`;

async function user(email, role, { separateIds = false } = {}) {
  const password = 'Tenant-link-test-password-42!';
  const record = await auth.createUser({ email, password, emailVerified: true });
  const userDocumentId = separateIds ? `user-${record.uid}` : record.uid;
  const userId = separateIds ? `account-${record.uid}` : record.uid;
  const fullName = role === 'TENANT' ? `Tenant ${email}` : `Owner ${email}`;
  await db.doc(`Users/${userDocumentId}`).set({ user_id: userId, firebase_uid: record.uid,
    email, full_name: fullName,
    phone_number: role === 'TENANT' ? '0901234567' : '', role, account_status: 'ACTIVE' });
  await db.doc(`AuthUidMappings/${record.uid}`).set({ user_document_id: userDocumentId, user_id: userId });
  const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return { uid: record.uid, userDocumentId, userId, email, fullName, token: (await response.json()).idToken };
}
const request = (account, path) => fetch(`${url}/${path}`, { headers: { Authorization: `Bearer ${account.token}` } });
const runQuery = (account, collection, conditions) => {
  const filters = conditions.map(([field, value]) => ({ fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: str(value) } }));
  return fetch(`${url}:runQuery`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${account.token}` },
    body: JSON.stringify({ structuredQuery: { from: [{ collectionId: collection }], where: filters.length === 1
      ? filters[0]
      : { compositeFilter: { op: 'AND', filters } } } }),
  });
};
const commit = (account, writes) => fetch(`${url}:commit`, { method: 'POST',
  headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${account.token}` },
  body: JSON.stringify({ writes }) });
const create = (path, fields, transforms = []) => ({ update: { name: docName(path), fields },
  currentDocument: { exists: false }, updateTransforms: transforms.map(now) });
const update = (path, fields, transforms = []) => ({ update: { name: docName(path), fields },
  currentDocument: { exists: true }, updateMask: { fieldPaths: Object.keys(fields) }, updateTransforms: transforms.map(now) });
const invitation = (owner, tenantId, hash, expiresAt = new Date(Date.now() + 86400000)) => create(
  `TenantLinkInvitations/${hash}`, { owner_id: str(owner.uid), tenant_id: str(tenantId), contract_id: str(contractForTenant(tenantId)), status: str('PENDING'),
    created_by: str(owner.uid), expires_at: ts(expiresAt) }, ['created_at']);
function contractForTenant(tenantId) {
  return ({ 'link-profile': 'link-contract', 'link-profile-mapped': 'mapped-contract',
    'created-after-account': 'created-after-account', 'link-profile-other-owner': 'link-contract-other-owner',
    'link-profile-same-owner': 'link-contract-same-owner', 'link-profile-stale': 'link-contract-stale' })[tenantId] || 'unknown-contract';
}
const linkRequest = (tenant, invitationHash = hash) => [
  create(`TenantLinkInvitations/${invitationHash}/requests/${tenant.uid}`, {
    firebase_uid: str(tenant.uid), user_document_id: str(tenant.userDocumentId),
    full_name: str(tenant.fullName), email: str(tenant.email), status: str('PENDING'),
  }, ['created_at']),
  update(`TenantLinkInvitations/${invitationHash}`, { status: str('CLAIMED'), requested_by: str(tenant.uid) }, ['claimed_at']),
];
const hash = 'a'.repeat(64);
let owner, otherOwner, tenant, otherTenant;

before(async () => {
  owner = await user('link-owner@example.invalid', 'OWNER');
  otherOwner = await user('link-other-owner@example.invalid', 'OWNER');
  tenant = await user('link-tenant@example.invalid', 'TENANT');
  otherTenant = await user('link-other-tenant@example.invalid', 'TENANT');
  await db.doc('Tenants/link-profile').set({ tenant_id: 'link-profile', owner_id: owner.uid,
    user_id: null, link_status: 'UNLINKED', full_name: 'Tenant Holder', phone_number: '0901234567',
    phone_index_hash: '0'.repeat(64), created_for_contract_id: 'link-contract', email: '',
    identity_info: { date_of_birth: Timestamp.fromDate(new Date('1995-05-01T00:00:00Z')), gender: 'male' } });
  await db.doc('Properties/link-home').set({ owner_id: owner.uid, property_name: 'Link home' });
  await db.doc('Rooms/link-room').set({ property_id: 'link-home', room_number: 'A1' });
  await db.doc('Contracts/link-contract').set({ owner_id: owner.uid, property_id: 'link-home',
    room_id: 'link-room', tenant_id: 'link-profile', representative_tenant_id: 'link-profile', contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000 * 100)) });
});
after(async () => deleteApp(app));

test('invite request is owner-scoped, approval links once, and tenant reads only own contract', async () => {
  assert.equal((await request(tenant, 'Contracts/link-contract')).status, 403);
  assert.equal((await commit(owner, [invitation(owner, 'link-profile', hash)])).status, 200);
  assert.equal((await request(otherOwner, `TenantLinkInvitations/${hash}`)).status, 403);
  const submitted = await commit(tenant, linkRequest(tenant));
  assert.equal(submitted.status, 200, await submitted.text());
  assert.equal((await commit(otherTenant, linkRequest(otherTenant))).status, 403);

  const directLink =   update('Tenants/link-profile', { user_id: str(otherTenant.userDocumentId), link_status: str('LINKED'),
    linked_by: str(owner.uid), link_invitation_id: str(hash) }, ['linked_at', 'updated_at']);
  assert.equal((await commit(owner, [directLink])).status, 403);

  const approval = [
    update('Tenants/link-profile', { user_id: str(tenant.userDocumentId), link_status: str('LINKED'),
      linked_by: str(owner.uid), link_invitation_id: str(hash) }, ['linked_at', 'updated_at']),
    update(`TenantLinkInvitations/${hash}`, { status: str('USED'), approved_uid: str(tenant.uid) }, ['used_at']),
    update(`TenantLinkInvitations/${hash}/requests/${tenant.uid}`, { status: str('APPROVED') }, ['approved_at']),
  ];
  const approved = await commit(owner, approval);
  assert.equal(approved.status, 200, await approved.text());
  assert.equal((await request(tenant, 'Contracts/link-contract')).status, 200);
  const linkedProfile = await request(tenant, 'Tenants/link-profile');
  assert.equal(linkedProfile.status, 200);
  const identity = (await linkedProfile.json()).fields.identity_info.mapValue.fields;
  assert.equal(identity.gender.stringValue, 'male');
  assert.match(identity.date_of_birth.timestampValue, /^1995-05-01T00:00:00/);
  assert.equal((await request(otherTenant, 'Tenants/link-profile')).status, 403);
  assert.equal((await request(tenant, 'Rooms/link-room')).status, 403);
  assert.equal((await request(tenant, 'Properties/link-home')).status, 403);
  assert.equal((await request(tenant, `Users/${owner.uid}`)).status, 403);
  const tenantContracts = await runQuery(tenant, 'Contracts', [['tenant_id', 'link-profile'], ['owner_id', owner.uid]]);
  const tenantContractsBody = await tenantContracts.text();
  assert.equal(tenantContracts.status, 200, tenantContractsBody);
  assert.match(tenantContractsBody, /link-contract/);
  const linkedProfiles = await runQuery(tenant, 'Tenants', [['user_id', tenant.userDocumentId], ['link_status', 'LINKED']]);
  const linkedProfilesBody = await linkedProfiles.text();
  assert.equal(linkedProfiles.status, 200, linkedProfilesBody);
  assert.match(linkedProfilesBody, /link-profile/);
  assert.equal((await request(otherTenant, 'Contracts/link-contract')).status, 403);
  assert.equal((await commit(otherTenant, linkRequest(otherTenant))).status, 403);
  assert.equal((await db.doc('Tenants/link-profile').get()).get('user_id'), tenant.uid);
});

test('Tenant Linking resolves Users through AuthUidMappings', async () => {
  const mappedTenant = await user(
    'link-mapped-tenant@example.invalid',
    'TENANT',
    { separateIds: true },
  );
  const invitationHash = 'd'.repeat(64);
  await db.doc('Tenants/link-profile-mapped').set({
    tenant_id: 'link-profile-mapped',
    owner_id: owner.uid,
    user_id: null,
    link_status: 'UNLINKED',
    full_name: 'Mapped Tenant',
    phone_number: '0901234567',
    phone_index_hash: '2'.repeat(64),
    created_for_contract_id: 'mapped-contract',
    email: '',
    identity_info: {},
  });
  await db.doc('Contracts/mapped-contract').set({ owner_id: owner.uid, property_id: 'link-home', room_id: 'link-room-mapped', tenant_id: 'link-profile-mapped', contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000 * 100)) });
  assert.equal(
    (await commit(owner, [
      invitation(owner, 'link-profile-mapped', invitationHash),
    ])).status,
    200,
  );
  const submitted = await commit(
    mappedTenant,
    linkRequest(mappedTenant, invitationHash),
  );
  assert.equal(submitted.status, 200, await submitted.text());
  const approved = await commit(owner, [
    update(
      'Tenants/link-profile-mapped',
      {
        user_id: str(mappedTenant.userDocumentId),
        link_status: str('LINKED'),
        linked_by: str(owner.uid),
        link_invitation_id: str(invitationHash),
      },
      ['linked_at', 'updated_at'],
    ),
    update(
      `TenantLinkInvitations/${invitationHash}`,
      { status: str('USED'), approved_uid: str(mappedTenant.uid) },
      ['used_at'],
    ),
    update(
      `TenantLinkInvitations/${invitationHash}/requests/${mappedTenant.uid}`,
      { status: str('APPROVED') },
      ['approved_at'],
    ),
  ]);
  assert.equal(approved.status, 200, await approved.text());
  assert.equal(
    (await request(mappedTenant, `Users/${mappedTenant.userDocumentId}`)).status,
    200,
  );
  const profiles = await runQuery(mappedTenant, 'Tenants', [
    ['user_id', mappedTenant.userDocumentId],
    ['link_status', 'LINKED'],
  ]);
  const profilesBody = await profiles.text();
  assert.equal(profiles.status, 200, profilesBody);
  assert.match(profilesBody, /link-profile-mapped/);
});

test('Tenant can update only its own account contact fields', async () => {
  const profileUpdate = update(
    `Users/${tenant.userDocumentId}`,
    {
      full_name: str('Updated account name'),
      phone_number: str('0909999999'),
    },
    ['updated_at'],
  );
  assert.equal((await commit(tenant, [profileUpdate])).status, 200);
  tenant.fullName = 'Updated account name';
  for (const [field, value] of Object.entries({
    role: 'OWNER', account_status: 'DISABLED', owner_id: owner.uid,
    user_id: 'another-account', link_status: 'LINKED', linked_by: owner.uid,
    email: 'changed@example.invalid',
  })) {
    assert.equal(
      (await commit(tenant, [
        update(`Users/${tenant.userDocumentId}`, { [field]: str(value) }, ['updated_at']),
      ])).status,
      403,
      `${field} must not be writable`,
    );
  }
  assert.equal((await commit(tenant, [
    update('Tenants/link-profile', { owner_id: str(tenant.uid) }, ['updated_at']),
  ])).status, 403);
  assert.equal(
    (
      await commit(otherTenant, [
        update(`Users/${tenant.userDocumentId}`, {
          full_name: str('Unauthorized'),
        }),
      ])
    ).status,
    403,
  );
  assert.equal(
    (await db.doc('Tenants/link-profile').get()).get('full_name'),
    'Tenant Holder',
  );
});

test('Tenant cannot create an owner business profile', async () => {
  const result = await commit(tenant, [
    create('Tenants/tenant-created-profile', {
      tenant_id: str('tenant-created-profile'),
      owner_id: str(owner.uid),
      user_id: str(tenant.userDocumentId),
      link_status: str('LINKED'),
      full_name: str(tenant.fullName),
      phone_number: str('0909999999'),
    }, ['created_at', 'updated_at']),
  ]);
  assert.equal(result.status, 403);
  assert.equal((await db.doc('Tenants/tenant-created-profile').get()).exists, false);
});

test('a previously linked business profile and contract remain readable', async () => {
  await db.doc('Tenants/existing-linked-profile').set({
    tenant_id: 'existing-linked-profile', owner_id: owner.uid,
    user_id: otherTenant.userDocumentId, link_status: 'LINKED',
    linked_by: owner.uid, phone_index_hash: '3'.repeat(64),
  });
  await db.doc('Contracts/existing-linked-contract').set({
    owner_id: owner.uid, tenant_id: 'existing-linked-profile',
    representative_tenant_id: 'existing-linked-profile',
  });
  assert.equal((await request(otherTenant, 'Tenants/existing-linked-profile')).status, 200);
  assert.equal((await request(otherTenant, 'Contracts/existing-linked-contract')).status, 200);
  assert.equal((await request(tenant, 'Tenants/existing-linked-profile')).status, 403);
  const profile = await db.doc('Tenants/existing-linked-profile').get();
  assert.equal(profile.get('user_id'), otherTenant.userDocumentId);
  assert.equal(profile.get('linked_by'), owner.uid);
  assert.equal(profile.get('phone_index_hash'), '3'.repeat(64));
});

test('an existing Tenant account can link after an Owner creates a profile', async () => {
  const existing = await user('existing-before-profile@example.invalid', 'TENANT');
  const invitationHash = 'e'.repeat(64);
  await db.doc('Tenants/created-after-account').set({
    tenant_id: 'created-after-account', owner_id: owner.uid, user_id: null,
    link_status: 'UNLINKED', full_name: 'Business Tenant',
  });
  await db.doc('Contracts/created-after-account').set({
    owner_id: owner.uid, property_id: 'link-home', room_id: 'link-room',
    tenant_id: 'created-after-account', representative_tenant_id: 'created-after-account',
    contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000 * 100)),
  });
  assert.equal((await commit(owner, [
    invitation(owner, 'created-after-account', invitationHash),
  ])).status, 200);
  assert.equal((await commit(existing, linkRequest(existing, invitationHash))).status, 200);
  const approved = await commit(owner, [
    update('Tenants/created-after-account', {
      user_id: str(existing.userDocumentId), link_status: str('LINKED'),
      linked_by: str(owner.uid), link_invitation_id: str(invitationHash),
    }, ['linked_at', 'updated_at']),
    update(`TenantLinkInvitations/${invitationHash}`, {
      status: str('USED'), approved_uid: str(existing.uid),
    }, ['used_at']),
    update(`TenantLinkInvitations/${invitationHash}/requests/${existing.uid}`, {
      status: str('APPROVED'),
    }, ['approved_at']),
  ]);
  assert.equal(approved.status, 200, await approved.text());
  assert.equal((await request(existing, 'Tenants/created-after-account')).status, 200);
  assert.equal((await request(existing, 'Contracts/created-after-account')).status, 200);
});

test('tenant cannot create invitations, read another account, or use an expired invitation', async () => {
  assert.equal((await commit(tenant, [invitation(tenant, 'link-profile', 'b'.repeat(64))])).status, 403);
  await db.doc('TenantLinkInvitations/expired').set({ owner_id: owner.uid, tenant_id: 'link-profile',
    status: 'PENDING', created_by: owner.uid, created_at: Timestamp.now(),
    expires_at: Timestamp.fromDate(new Date(Date.now() - 1000)) });
  assert.equal((await request(tenant, 'TenantLinkInvitations/expired')).status, 403);
  assert.equal((await request(otherOwner, 'Tenants/link-profile')).status, 403);
  assert.equal((await request(otherTenant, 'Users/' + tenant.uid)).status, 403);
});

test('one Tenant account can link separately owned profiles across Owners', async () => {
  const secondHash = 'c'.repeat(64);
  await db.doc('Tenants/link-profile-other-owner').set({
    tenant_id: 'link-profile-other-owner', owner_id: otherOwner.uid,
    user_id: null, link_status: 'UNLINKED', full_name: 'Tenant Holder',
    phone_number: '0901234567', phone_index_hash: '1'.repeat(64),
    created_for_contract_id: 'link-contract-other-owner', email: '', identity_info: {},
  });
  await db.doc('Properties/link-home-other-owner').set({ owner_id: otherOwner.uid, property_name: 'Other owner home' });
  await db.doc('Rooms/link-room-other-owner').set({ property_id: 'link-home-other-owner', room_number: 'B1' });
  await db.doc('Contracts/link-contract-other-owner').set({ owner_id: otherOwner.uid,
    property_id: 'link-home-other-owner', room_id: 'link-room-other-owner',
    tenant_id: 'link-profile-other-owner', representative_tenant_id: 'link-profile-other-owner',
    contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000 * 100)) });
  assert.equal((await commit(otherOwner, [invitation(otherOwner, 'link-profile-other-owner', secondHash)])).status, 200);
  const submitted = await commit(tenant, linkRequest(tenant, secondHash));
  assert.equal(submitted.status, 200, await submitted.text());
  const approved = await commit(otherOwner, [
    update('Tenants/link-profile-other-owner', { user_id: str(tenant.userDocumentId), link_status: str('LINKED'),
      linked_by: str(otherOwner.uid), link_invitation_id: str(secondHash) }, ['linked_at', 'updated_at']),
    update(`TenantLinkInvitations/${secondHash}`, { status: str('USED'), approved_uid: str(tenant.uid) }, ['used_at']),
    update(`TenantLinkInvitations/${secondHash}/requests/${tenant.uid}`, { status: str('APPROVED') }, ['approved_at']),
  ]);
  assert.equal(approved.status, 200, await approved.text());
  for (const [profileOwner, foreignOwner, tenantId, contractId] of [
    [owner, otherOwner, 'link-profile', 'link-contract'],
    [otherOwner, owner, 'link-profile-other-owner', 'link-contract-other-owner'],
  ]) {
    assert.equal((await request(tenant, `Tenants/${tenantId}`)).status, 200);
    assert.equal((await request(tenant, `Contracts/${contractId}`)).status, 200);
    assert.equal((await request(foreignOwner, `Tenants/${tenantId}`)).status, 403);
  }

  // Keep the first profile and its ended contract as history, then link a
  // second profile created by the same Owner. A Tenant account is not limited
  // to one Tenant business profile per Owner.
  await db.doc('Contracts/link-contract').update({ contract_status: 'ENDED' });
  const sameOwnerHash = 'f'.repeat(64);
  await db.doc('Tenants/link-profile-same-owner').set({
    tenant_id: 'link-profile-same-owner', owner_id: owner.uid,
    user_id: null, link_status: 'UNLINKED', full_name: 'Tenant Second Lease',
    phone_number: '0901234567', phone_index_hash: '2'.repeat(64),
    created_for_contract_id: 'link-contract-same-owner', email: '', identity_info: {},
  });
  await db.doc('Properties/link-home-same-owner').set({
    owner_id: owner.uid, property_name: 'Owner home two',
  });
  await db.doc('Rooms/link-room-same-owner').set({
    property_id: 'link-home-same-owner', room_number: 'A2',
  });
  await db.doc('Contracts/link-contract-same-owner').set({
    owner_id: owner.uid, property_id: 'link-home-same-owner',
    room_id: 'link-room-same-owner', tenant_id: 'link-profile-same-owner',
    representative_tenant_id: 'link-profile-same-owner', contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000 * 100)),
  });
  assert.equal((await commit(owner, [
    invitation(owner, 'link-profile-same-owner', sameOwnerHash),
  ])).status, 200);
  const sameOwnerRequest = await commit(tenant, linkRequest(tenant, sameOwnerHash));
  assert.equal(sameOwnerRequest.status, 200, await sameOwnerRequest.text());
  const sameOwnerApproval = await commit(owner, [
    update('Tenants/link-profile-same-owner', {
      user_id: str(tenant.userDocumentId), link_status: str('LINKED'),
      linked_by: str(owner.uid), link_invitation_id: str(sameOwnerHash),
    }, ['linked_at', 'updated_at']),
    update(`TenantLinkInvitations/${sameOwnerHash}`, {
      status: str('USED'), approved_uid: str(tenant.uid),
    }, ['used_at']),
    update(`TenantLinkInvitations/${sameOwnerHash}/requests/${tenant.uid}`, {
      status: str('APPROVED'),
    }, ['approved_at']),
  ]);
  assert.equal(sameOwnerApproval.status, 200, await sameOwnerApproval.text());
  assert.equal((await request(tenant, 'Contracts/link-contract')).status, 200);
  assert.equal((await request(tenant, 'Contracts/link-contract-same-owner')).status, 200);
  const allLinkedProfiles = await runQuery(tenant, 'Tenants', [
    ['user_id', tenant.userDocumentId], ['link_status', 'LINKED'],
  ]);
  const allLinkedBody = await allLinkedProfiles.text();
  assert.equal(allLinkedProfiles.status, 200, allLinkedBody);
  assert.match(allLinkedBody, /link-profile/);
  assert.match(allLinkedBody, /link-profile-other-owner/);
  assert.match(allLinkedBody, /link-profile-same-owner/);
});

test('expired or ended contract invitation cannot be created, claimed, or approved', async () => {
  const staleTenantId = 'link-profile-stale';
  const staleContractId = 'link-contract-stale';
  await db.doc(`Tenants/${staleTenantId}`).set({ tenant_id: staleTenantId, owner_id: owner.uid, user_id: null, link_status: 'UNLINKED' });
  await db.doc(`Contracts/${staleContractId}`).set({ owner_id: owner.uid, tenant_id: staleTenantId, property_id: 'link-home', room_id: 'link-room', contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000)) });
  const staleHash = '9'.repeat(64);
  const created = await commit(owner, [invitation(owner, staleTenantId, staleHash)]);
  assert.equal(created.status, 200, await created.text());
  await db.doc(`Contracts/${staleContractId}`).update({ contract_status: 'ENDED' });
  const claim = await commit(tenant, linkRequest(tenant, staleHash));
  assert.equal(claim.status, 403);
  assert.equal((await db.doc(`TenantLinkInvitations/${staleHash}`).get()).get('status'), 'PENDING');

  const claimedHash = '8'.repeat(64);
  await db.doc(`Contracts/${staleContractId}`).update({ contract_status: 'ACTIVE', end_date: Timestamp.fromDate(new Date(Date.now() + 86400000)) });
  assert.equal((await commit(owner, [invitation(owner, staleTenantId, claimedHash)])).status, 200);
  assert.equal((await commit(tenant, linkRequest(tenant, claimedHash))).status, 200);
  await db.doc(`Contracts/${staleContractId}`).update({ contract_status: 'ENDED' });
  const approval = await commit(owner, [
    update(`Tenants/${staleTenantId}`, { user_id: str(tenant.userDocumentId), link_status: str('LINKED'), linked_by: str(owner.uid), link_invitation_id: str(claimedHash) }, ['linked_at', 'updated_at']),
    update(`TenantLinkInvitations/${claimedHash}`, { status: str('USED'), approved_uid: str(tenant.uid) }, ['used_at']),
    update(`TenantLinkInvitations/${claimedHash}/requests/${tenant.uid}`, { status: str('APPROVED') }, ['approved_at']),
  ]);
  assert.equal(approval.status, 403);
  assert.equal((await db.doc(`Tenants/${staleTenantId}`).get()).get('user_id'), null);

  const archivedHash = '7'.repeat(64);
  await db.doc(`Contracts/${staleContractId}`).update({
    contract_status: 'ACTIVE', archived: true,
    end_date: Timestamp.fromDate(new Date(Date.now() + 86400000)),
  });
  assert.equal((await commit(owner, [invitation(owner, staleTenantId, archivedHash)])).status, 403);
  const oldCodeClaim = await commit(tenant, linkRequest(tenant, staleHash));
  assert.equal(oldCodeClaim.status, 403);

  await db.doc(`Contracts/${staleContractId}`).update({
    contract_status: 'ACTIVE', archived: false,
    end_date: Timestamp.fromDate(new Date(Date.now() - 1000)),
  });
  const naturallyExpiredInvite = '6'.repeat(64);
  assert.equal((await commit(owner, [invitation(owner, staleTenantId, naturallyExpiredInvite)])).status, 403);
  await db.doc(`Contracts/${staleContractId}`).update({
    contract_status: 'ACTIVE', archived: false,
    end_date: Timestamp.fromDate(new Date(Date.now() + 86400000)),
  });
  const naturallyExpiredHash = '5'.repeat(64);
  assert.equal((await commit(owner, [invitation(owner, staleTenantId, naturallyExpiredHash)])).status, 200);
  await db.doc(`Contracts/${staleContractId}`).update({
    end_date: Timestamp.fromDate(new Date(Date.now() - 1000)),
  });
  assert.equal((await commit(tenant, linkRequest(tenant, naturallyExpiredHash))).status, 403);
});
