'use strict';

const { createHash } = require('node:crypto');
const { readFileSync, realpathSync } = require('node:fs');
const path = require('node:path');

const args = process.argv.slice(2);
const value = (flag) => {
  const index = args.indexOf(flag);
  return index < 0 ? undefined : args[index + 1];
};
const project = value('--project');
const phase = value('--phase');
const expected = value('--fingerprint');
const expectedRules = value('--rules-sha256');
const ownerUpdateTime = value('--owner-update-time');
const confirmed = args.includes('--confirm-no-concurrent-writes');
const known = new Set([
  '--project', project, '--phase', phase, '--fingerprint', expected,
  '--rules-sha256', expectedRules, '--owner-update-time', ownerUpdateTime,
  '--confirm-no-concurrent-writes',
]);
if (args.some((arg) => !known.has(arg)) ||
    !['demo-rentflow', 'rentflow-2026'].includes(project) ||
    !['inspect', 'prepare', 'verify', 'enable'].includes(phase)) {
  throw new Error('Specify an allowed project and phase: inspect, prepare, verify or enable.');
}
if ((project === 'demo-rentflow') !== Boolean(process.env.FIRESTORE_EMULATOR_HOST)) {
  throw new Error('Demo requires an emulator; production must not use an emulator.');
}
if (phase !== 'inspect' && (!/^[a-f0-9]{64}$/.test(expected || '') ||
    !/^[a-f0-9]{64}$/.test(expectedRules || ''))) {
  throw new Error('This phase requires the inspected fingerprint and Rules SHA-256.');
}
if (['prepare', 'enable'].includes(phase) && !confirmed) {
  throw new Error('Writes require confirmation that concurrent changes are paused.');
}
if (['verify', 'enable'].includes(phase) &&
    !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z$/.test(ownerUpdateTime || '')) {
  throw new Error('This phase requires the prepared Owner setting update time.');
}

const database = `projects/${project}/databases/(default)`;
const root = `${database}/documents`;
const localRules = path.resolve(__dirname, '../firestore.rules');
const hash = (value) => createHash('sha256').update(value).digest('hex');
let token;

async function request(host, method, url, body) {
  const response = await fetch(`${host}/v1/${url}`, {
    method,
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  if (!response.ok) throw new Error(`Request failed (HTTP ${response.status}).`);
  return response.json();
}

const firestoreHost = project === 'demo-rentflow'
  ? `http://${process.env.FIRESTORE_EMULATOR_HOST}`
  : 'https://firestore.googleapis.com';
const firestore = (method, url, body) => request(firestoreHost, method, url, body);

async function snapshot(transaction) {
  const collections = [
    'Users', 'AuthEmailReservations', 'AuthLegacyUidBlocks',
    'AuthUidMappings', 'AuthRegistrationSettings',
  ];
  const results = await Promise.all(collections.map(async (collection) => {
    const rows = await firestore('POST', `${root}:runQuery`, {
      structuredQuery: { from: [{ collectionId: collection }] },
      ...(transaction ? { transaction } : {}),
    });
    if (!Array.isArray(rows) || rows.some((row) => row.error)) {
      throw new Error(`Incomplete read of ${collection}.`);
    }
    const documents = rows.filter((row) => row.document).map((row) => row.document);
    if (documents.some((doc) =>
      !doc.name.startsWith(`${root}/${collection}/`) || !doc.updateTime)) {
      throw new Error(`Invalid document result in ${collection}.`);
    }
    documents.sort((a, b) => a.name.localeCompare(b.name));
    return [collection, documents];
  }));
  return Object.fromEntries(results);
}

function inspect(data) {
  const docs = (collection) => new Map(data[collection].map((doc) => [
    doc.name.slice(`${root}/${collection}/`.length), doc,
  ]));
  const users = docs('Users');
  const reservations = docs('AuthEmailReservations');
  const blocks = docs('AuthLegacyUidBlocks');
  const mappings = docs('AuthUidMappings');
  const settings = docs('AuthRegistrationSettings');
  const field = (doc, key) => doc?.fields?.[key]?.stringValue;
  const emails = new Set();
  const uids = new Set();
  let protectedByBlock = 0;
  let protectedByMapping = 0;
  let matchedMappings = 0;
  for (const [id, user] of users) {
    const email = field(user, 'email');
    const uid = field(user, 'firebase_uid');
    const userId = field(user, 'user_id');
    if (!email || email !== email.trim() || !/^[\x21-\x7e]+$/.test(email) ||
        email.includes('/') || !uid || uid.includes('/') || !id || id.includes('/')) {
      throw new Error('A User has an invalid identity.');
    }
    const normalizedEmail = email.toLowerCase();
    if (emails.has(normalizedEmail) || uids.has(uid)) {
      throw new Error('Duplicate normalized email or Firebase UID.');
    }
    emails.add(normalizedEmail);
    uids.add(uid);
    if (field(reservations.get(normalizedEmail), 'firebase_uid') !== uid) {
      throw new Error('A User reservation is missing or inconsistent.');
    }
    const block = blocks.get(uid);
    const mapping = mappings.get(uid);
    const validMapping = mapping && userId &&
      field(mapping, 'user_document_id') === id && field(mapping, 'user_id') === userId;
    if (mapping && !validMapping) throw new Error('A User mapping is inconsistent.');
    if (validMapping) matchedMappings++;
    if (block) {
      if (field(block, 'firebase_uid') !== uid) throw new Error('A UID block is inconsistent.');
      protectedByBlock++;
    } else if (validMapping) {
      protectedByMapping++;
    } else {
      throw new Error('A User has neither a valid UID block nor a matching mapping.');
    }
  }
  if (settings.get('tenant')?.fields?.enabled?.booleanValue !== true) {
    throw new Error('Tenant registration setting is not enabled.');
  }
  const owner = settings.get('owner');
  const ownerEnabled = owner?.fields?.enabled?.booleanValue;
  if (owner && typeof ownerEnabled !== 'boolean') {
    throw new Error('Owner registration setting is invalid.');
  }
  const stable = {
    ...data,
    AuthRegistrationSettings: data.AuthRegistrationSettings.filter(
      (doc) => doc.name !== `${root}/AuthRegistrationSettings/owner`,
    ),
  };
  return {
    owner, ownerEnabled,
    fingerprint: hash(JSON.stringify(stable)),
    stats: {
      users: users.size, reservations: reservations.size, uidBlocks: blocks.size,
      mappings: mappings.size, matchedMappings, protectedByBlock, protectedByMapping,
      duplicateEmails: 0, duplicateUids: 0, tenantEnabled: true,
    },
  };
}

async function deployedRulesMatch(rules) {
  if (project === 'demo-rentflow') return null;
  const release = await request(
    'https://firebaserules.googleapis.com', 'GET',
    `projects/${project}/releases/cloud.firestore`,
  );
  if (typeof release.rulesetName !== 'string' ||
      !release.rulesetName.startsWith(`projects/${project}/rulesets/`)) {
    throw new Error('Unexpected Firestore Rules release.');
  }
  const ruleset = await request(
    'https://firebaserules.googleapis.com', 'GET', release.rulesetName,
  );
  const files = ruleset.source?.files;
  return Array.isArray(files) && files.length === 1 && files[0].content === rules;
}

async function verifyDeployedRules(rules) {
  if (await deployedRulesMatch(rules) === false) {
    throw new Error('Deployed Firestore Rules do not match the tested local file.');
  }
}

async function main() {
  if (project === 'demo-rentflow') {
    token = 'owner';
  } else {
    const cli = process.env.FIREBASE_CLI_PATH;
    if (!cli) throw new Error('Set FIREBASE_CLI_PATH to the Firebase CLI executable.');
    const library = path.dirname(path.dirname(realpathSync(cli)));
    const auth = require(path.join(library, 'auth'));
    const api = require(path.join(library, 'apiv2'));
    const account = auth.getProjectDefaultAccount(process.cwd());
    if (!account) throw new Error('No Firebase CLI account available.');
    auth.setActiveAccount({}, account);
    token = await api.getAccessToken();
    const metadata = await firestore('GET', database);
    if (metadata.name !== database || metadata.locationId !== 'asia-southeast1') {
      throw new Error('Unexpected database or region.');
    }
  }
  const rules = readFileSync(localRules, 'utf8');
  const rulesHash = hash(rules);
  if (phase !== 'inspect' && rulesHash !== expectedRules) {
    throw new Error('Local Rules changed after inspection.');
  }
  if (phase === 'inspect') {
    const first = inspect(await snapshot());
    const second = inspect(await snapshot());
    if (first.fingerprint !== second.fingerprint ||
        JSON.stringify(first.owner) !== JSON.stringify(second.owner)) {
      throw new Error('Documents changed between reads.');
    }
    console.log(JSON.stringify({
      project, database: '(default)', ...second.stats,
      ownerEnabled: second.owner ? second.ownerEnabled : 'absent',
      ...(second.owner ? { ownerUpdateTime: second.owner.updateTime } : {}),
      rulesMatch: await deployedRulesMatch(rules),
      fingerprint: second.fingerprint, rulesSha256: rulesHash,
    }));
    return;
  }
  if (phase === 'verify' || phase === 'enable') await verifyDeployedRules(rules);
  if (phase === 'verify') {
    const state = inspect(await snapshot());
    if (state.fingerprint !== expected || !state.owner || state.ownerEnabled !== false ||
        state.owner.updateTime !== ownerUpdateTime) {
      throw new Error('Snapshot changed or Owner is not disabled.');
    }
    console.log(JSON.stringify({
      ...state.stats, ownerEnabled: false,
      rulesMatch: project === 'demo-rentflow' ? 'not-checked-on-emulator' : true,
    }));
    return;
  }
  let transaction;
  let commitAttempted = false;
  let committed = false;
  try {
    ({ transaction } = await firestore('POST', `${root}:beginTransaction`, {
      options: { readWrite: {} },
    }));
    const state = inspect(await snapshot(transaction));
    if (state.fingerprint !== expected) throw new Error('Protected documents changed.');
    if (phase === 'prepare' && state.owner) throw new Error('Owner setting already exists.');
    if (phase === 'enable' && (!state.owner || state.ownerEnabled !== false ||
        state.owner.updateTime !== ownerUpdateTime)) {
      throw new Error('Owner setting is not disabled.');
    }
    const write = {
      update: {
        name: `${root}/AuthRegistrationSettings/owner`,
        fields: { enabled: { booleanValue: phase === 'enable' } },
      },
      currentDocument: phase === 'prepare'
        ? { exists: false }
        : { updateTime: state.owner.updateTime },
      ...(phase === 'enable' ? { updateMask: { fieldPaths: ['enabled'] } } : {}),
    };
    commitAttempted = true;
    await firestore('POST', `${root}:commit`, { transaction, writes: [write] });
    committed = true;
    const after = inspect(await snapshot());
    if (after.fingerprint !== expected || !after.owner ||
        after.ownerEnabled !== (phase === 'enable')) {
      throw new Error('Post-commit verification failed; stop and inspect production.');
    }
    if (phase === 'enable') await verifyDeployedRules(rules);
    console.log(JSON.stringify({
      ...after.stats, ownerEnabled: after.ownerEnabled, ownerUpdateTime: after.owner.updateTime,
    }));
  } catch (error) {
    if (commitAttempted && !committed) {
      console.error('Commit outcome is unknown; inspect the setting before any retry.');
    } else if (transaction && !committed) {
      try {
        await firestore('POST', `${root}:rollback`, { transaction });
      } catch {
        console.error('Rollback could not be confirmed.');
      }
    }
    throw error;
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
