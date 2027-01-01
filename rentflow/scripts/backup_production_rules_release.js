'use strict';

// Read the active Production Firestore Rules through the authenticated Firebase
// CLI session and save an exact-byte rollback artifact. Never prints credentials.
const { createHash } = require('node:crypto');
const { mkdirSync, writeFileSync, existsSync } = require('node:fs');
const path = require('node:path');

const project = process.env.FIREBASE_RULES_READ_PROJECT;
const cli = process.env.FIREBASE_CLI_PATH;
if (project !== 'rentflow-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || !cli) {
  throw new Error('Production Rules backup guard failed.');
}

async function main() {
  const library = path.dirname(path.dirname(require('node:fs').realpathSync(cli)));
  const auth = require(path.join(library, 'auth'));
  const api = require(path.join(library, 'apiv2'));
  const account = auth.getProjectDefaultAccount(process.cwd());
  if (!account) throw new Error('No active Firebase CLI account.');
  auth.setActiveAccount({}, account);
  const token = await api.getAccessToken();
  const root = 'https://firebaserules.googleapis.com/v1';
  const releaseName = `projects/${project}/releases/cloud.firestore`;
  const releaseResponse = await fetch(`${root}/${releaseName}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!releaseResponse.ok) throw new Error(`Production release read failed: HTTP ${releaseResponse.status}.`);
  const release = await releaseResponse.json();
  if (!release.rulesetName?.startsWith(`projects/${project}/rulesets/`)) {
    throw new Error('Production release points to an unexpected Ruleset.');
  }
  const rulesResponse = await fetch(`${root}/${release.rulesetName}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!rulesResponse.ok) throw new Error(`Production Ruleset read failed: HTTP ${rulesResponse.status}.`);
  const ruleset = await rulesResponse.json();
  const files = ruleset.source?.files;
  if (!Array.isArray(files) || files.length !== 1 || typeof files[0].content !== 'string') {
    throw new Error('Production Ruleset did not contain exactly one source file.');
  }
  const source = files[0].content;
  const sha256 = createHash('sha256').update(source).digest('hex');
  const id = release.rulesetName.split('/').at(-1);
  const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d{3}Z$/, 'Z');
  const dir = path.join(process.cwd(), 'docs/firebase/backups');
  mkdirSync(dir, { recursive: true });
  const base = `rentflow-2026-${id}-${stamp}`;
  const rulesPath = path.join(dir, `${base}.rules`);
  const metadataPath = path.join(dir, `${base}.json`);
  if (existsSync(rulesPath) || existsSync(metadataPath)) throw new Error('Backup path already exists; refusing to overwrite.');
  writeFileSync(rulesPath, source, { flag: 'wx', mode: 0o600 });
  writeFileSync(metadataPath, JSON.stringify({ projectId: project, releaseName,
    rulesetId: id, sha256, sourceBytes: Buffer.byteLength(source),
    backedUpAt: new Date().toISOString(), rulesFile: path.basename(rulesPath) }, null, 2) + '\n',
  { flag: 'wx', mode: 0o600 });
  const writtenHash = createHash('sha256').update(require('node:fs').readFileSync(rulesPath)).digest('hex');
  if (writtenHash !== sha256) throw new Error('Backup hash verification failed.');
  process.stdout.write(JSON.stringify({ projectId: project, rulesetId: id, sha256,
    sourceBytes: Buffer.byteLength(source), backupPath: path.relative(process.cwd(), rulesPath),
    metadataPath: path.relative(process.cwd(), metadataPath), backupVerified: true }) + '\n');
}

main().catch((error) => {
  process.stderr.write(`Production Rules backup failed: ${error.message}\n`);
  process.exitCode = 1;
});
