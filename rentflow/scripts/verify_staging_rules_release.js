'use strict';

// Reads the Staging Firestore Rules release via the Firebase CLI's active
// account. Credentials are held in memory and are never printed or persisted.
const { createHash } = require('node:crypto');
const { realpathSync } = require('node:fs');
const path = require('node:path');
const project = process.env.FIREBASE_RULES_READ_PROJECT;
const cli = process.env.FIREBASE_CLI_PATH;
if (project !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || !cli) {
  throw new Error('Read-only Staging Rules verification guard failed.');
}

async function main() {
  const library = path.dirname(path.dirname(realpathSync(cli)));
  const auth = require(path.join(library, 'auth'));
  const api = require(path.join(library, 'apiv2'));
  const account = auth.getProjectDefaultAccount(process.cwd());
  if (!account) throw new Error('No active Firebase CLI account.');
  auth.setActiveAccount({}, account);
  const token = await api.getAccessToken();
  const endpoint = 'https://firebaserules.googleapis.com/v1';
  const releaseName = `projects/${project}/releases/cloud.firestore`;
  const releaseResponse = await fetch(`${endpoint}/${releaseName}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!releaseResponse.ok) throw new Error(`Release read failed: HTTP ${releaseResponse.status}.`);
  const release = await releaseResponse.json();
  if (typeof release.rulesetName !== 'string' ||
      !release.rulesetName.startsWith(`projects/${project}/rulesets/`)) {
    throw new Error('Unexpected Staging ruleset name.');
  }
  const rulesResponse = await fetch(`${endpoint}/${release.rulesetName}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!rulesResponse.ok) throw new Error(`Ruleset read failed: HTTP ${rulesResponse.status}.`);
  const ruleset = await rulesResponse.json();
  const files = ruleset.source?.files;
  if (!Array.isArray(files) || files.length !== 1 || typeof files[0].content !== 'string') {
    throw new Error('Staging release did not contain one Firestore Rules source file.');
  }
  process.stdout.write(JSON.stringify({ projectId: project, releaseName,
    rulesetId: release.rulesetName.split('/').at(-1),
    sha256: createHash('sha256').update(files[0].content).digest('hex'),
    sourceBytes: Buffer.byteLength(files[0].content) }) + '\n');
}
main().catch((error) => {
  process.stderr.write(`Staging Rules verification failed: ${error.message}\n`);
  process.exitCode = 1;
});
