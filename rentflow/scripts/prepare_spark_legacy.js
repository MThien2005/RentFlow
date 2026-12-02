'use strict';

const { createHash } = require('node:crypto');
const { realpathSync } = require('node:fs');
const path = require('node:path');

const args = process.argv.slice(2);
function value(flag) {
  const index = args.indexOf(flag);
  return index < 0 ? undefined : args[index + 1];
}
const project = value('--project');
const apply = args.includes('--apply');
const verify = args.includes('--verify');
const fingerprint = value('--expected-fingerprint');
const quiescent = args.includes('--confirm-no-concurrent-writes');
const allowed = new Set([
  '--project', project, '--apply', '--verify', '--expected-fingerprint', fingerprint,
  '--confirm-no-concurrent-writes',
]);
if (args.some((arg) => !allowed.has(arg)) ||
    !['demo-rentflow', 'rentflow-2026'].includes(project)) {
  throw new Error('Specify --project demo-rentflow or rentflow-2026.');
}
if ((project === 'demo-rentflow') !== Boolean(process.env.FIRESTORE_EMULATOR_HOST)) {
  throw new Error('Demo requires an emulator; production must not use an emulator.');
}
if (apply && verify) throw new Error('Choose either --apply or --verify.');
if (apply && (!quiescent || !/^[a-f0-9]{64}$/.test(fingerprint || ''))) {
  throw new Error('Apply requires --confirm-no-concurrent-writes and --expected-fingerprint.');
}
if (verify && !/^[a-f0-9]{64}$/.test(fingerprint || '')) {
  throw new Error('Verify requires --expected-fingerprint.');
}

const database = `projects/${project}/databases/(default)`;
const documents = `${database}/documents`;
let token;

async function request(method, url, body) {
  const host = project === 'demo-rentflow'
    ? `http://${process.env.FIRESTORE_EMULATOR_HOST}`
    : 'https://firestore.googleapis.com';
  const response = await fetch(`${host}/v1/${url}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  if (!response.ok) throw new Error(`Firestore request failed (HTTP ${response.status}).`);
  return response.json();
}

async function users(transaction) {
  const response = await request('POST', `${documents}:runQuery`, {
    structuredQuery: {
      from: [{ collectionId: 'Users' }],
      select: { fields: [{ fieldPath: 'firebase_uid' }, { fieldPath: 'email' }] },
    },
    ...(transaction ? { transaction } : {}),
  });
  const list = response.filter((row) => row.document).map(({ document }) => {
    const uid = document.fields?.firebase_uid?.stringValue;
    const email = document.fields?.email?.stringValue;
    if (typeof uid !== 'string' || !uid || uid.includes('/') ||
        typeof email !== 'string' || !email || email !== email.trim() ||
        !/^[\x21-\x7e]+$/.test(email) || email.includes('/') ||
        !document.name.startsWith(`${documents}/Users/`) || !document.updateTime) {
      throw new Error('Invalid legacy user identity; no writes performed.');
    }
    return { name: document.name, updateTime: document.updateTime, uid, email: email.toLowerCase() };
  });
  if (list.length !== 2 ||
      new Set(list.map((user) => user.uid)).size !== list.length ||
      new Set(list.map((user) => user.email)).size !== list.length ||
      new Set(list.map((user) => user.name)).size !== list.length) {
    throw new Error('Legacy user count or identity uniqueness changed; no writes performed.');
  }
  return list.sort((a, b) => a.name.localeCompare(b.name));
}

function digest(list) {
  return createHash('sha256').update(JSON.stringify(list)).digest('hex');
}

function targets(list) {
  return [
    ...list.flatMap((user) => [
      { name: `${documents}/AuthEmailReservations/${user.email}`, uid: user.uid },
      { name: `${documents}/AuthLegacyUidBlocks/${user.uid}`, uid: user.uid },
    ]),
    { name: `${documents}/AuthRegistrationSettings/tenant`, setting: true },
  ];
}

async function checkAbsent(items, transaction) {
  const result = await request('POST', `${documents}:batchGet`, {
    documents: items.map((item) => item.name),
    ...(transaction ? { transaction } : {}),
  });
  const missing = new Set(result.map((item) => item.missing).filter(Boolean));
  if (missing.size !== items.length || items.some((item) => !missing.has(item.name))) {
    throw new Error('A protection document already exists or could not be checked; no writes performed.');
  }
}

function writes(items) {
  return items.map((item) => ({
    update: {
      name: item.name,
      fields: item.setting
        ? { enabled: { booleanValue: false } }
        : { firebase_uid: { stringValue: item.uid } },
    },
    currentDocument: { exists: false },
    ...(item.setting ? {} : {
      updateTransforms: [{ fieldPath: 'created_at', setToServerValue: 'REQUEST_TIME' }],
    }),
  }));
}

async function verifyProtection(list, expected) {
  if (digest(list) !== expected) throw new Error('Users changed; registration must remain disabled.');
  const items = targets(list);
  const result = await request('POST', `${documents}:batchGet`, { documents: items.map((item) => item.name) });
  const found = new Map(result.filter((item) => item.found).map((item) => [item.found.name, item.found]));
  if (found.size !== items.length || items.some((item) => item.setting
    ? found.get(item.name)?.fields?.enabled?.booleanValue !== false
    : found.get(item.name)?.fields?.firebase_uid?.stringValue !== item.uid ||
      typeof found.get(item.name)?.fields?.created_at?.timestampValue !== 'string')) {
    throw new Error('Protection verification failed; registration must remain disabled.');
  }
  if (digest(await users()) !== expected) {
    throw new Error('Users changed during verification; registration must remain disabled.');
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
    const metadata = await request('GET', database);
    if (metadata.name !== database || metadata.locationId !== 'asia-southeast1') {
      throw new Error('Unexpected project, database or location.');
    }
  }

  if (verify) {
    await verifyProtection(await users(), fingerprint);
    console.log('Verified all legacy protections and the disabled registration setting.');
    return;
  }

  if (!apply) {
    const list = await users();
    await checkAbsent(targets(list));
    console.log(JSON.stringify({
      project, database: '(default)', users: list.length,
      emailReservations: list.length, uidBlocks: list.length,
      registrationSetting: 'absent', fingerprint: digest(list),
      mode: 'read-only',
    }));
    return;
  }

  let transaction;
  let committed = false;
  let commitAttempted = false;
  try {
    ({ transaction } = await request('POST', `${documents}:beginTransaction`, {
      options: { readWrite: {} },
    }));
    const list = await users(transaction);
    const items = targets(list);
    if (digest(list) !== fingerprint) throw new Error('Users changed since the approved plan; no writes performed.');
    await checkAbsent(items, transaction);
    commitAttempted = true;
    await request('POST', `${documents}:commit`, { transaction, writes: writes(items) });
    committed = true;
    console.log('Protection documents created atomically; registration remains disabled.');
    await verifyProtection(await users(), fingerprint);
    console.log('Verified all legacy protections and the disabled registration setting.');
  } catch (error) {
    if (commitAttempted && !committed) {
      console.error('Commit outcome is unknown; inspect production before any retry.');
    } else if (transaction && !committed) {
      try {
        await request('POST', `${documents}:rollback`, { transaction });
      } catch {
        console.error('Transaction rollback could not be confirmed.');
      }
    }
    throw error;
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
