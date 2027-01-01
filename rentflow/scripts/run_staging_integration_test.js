'use strict';

// Stage-only AppRouter runner. It reads the password from a private 0600
// .env.staging.test file, creates a private temporary Dart-define file,
// redacts the password from test output, and removes the file after Flutter.
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const allowed = new Map([
  ['owner', 'owner.rfstg@rentflow.invalid'],
  ['manager', 'manager.acceptance.rfstg@rentflow.invalid'],
  ['manager-notification', 'manager.notification.rfstg@rentflow.invalid'],
  ['tenant-old', 'tenant.rfstg@rentflow.invalid'],
  ['tenant-replacement', 'tenant.replacement.rfstg@rentflow.invalid'],
]);
const args = process.argv.slice(2);
const roleIndex = args.indexOf('--role');
const deviceIndex = args.indexOf('--device');
const separator = args.indexOf('--');
const role = roleIndex >= 0 ? args[roleIndex + 1] : '';
const device = deviceIndex >= 0 ? args[deviceIndex + 1] : '';
const defines = separator >= 0 ? args.slice(separator + 1) : [];
if (process.env.GCLOUD_PROJECT !== 'rentflow-staging-2026' || process.env.FIRESTORE_EMULATOR_HOST ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST || !allowed.has(role) || !device ||
    defines.some((value) => !/^[A-Z0-9_]+=[A-Za-z0-9_./:@ -]+$/.test(value))) {
  throw new Error('Usage: GCLOUD_PROJECT=rentflow-staging-2026 node scripts/run_staging_integration_test.js --role <owner|manager|manager-notification|tenant-old|tenant-replacement> --device <simulator-udid> [-- DEFINE=value ...]');
}

const email = allowed.get(role);
const envPath = path.resolve('.env.staging.test');
const envStat = fs.statSync(envPath);
if ((envStat.mode & 0o077) !== 0) throw new Error('.env.staging.test must have mode 0600.');
const env = Object.fromEntries(fs.readFileSync(envPath, 'utf8').split(/\r?\n/).filter(Boolean).map((line) => {
  const separator = line.indexOf('=');
  return [line.slice(0, separator), line.slice(separator + 1)];
}));
if (env.FIREBASE_PROJECT_ID !== 'rentflow-staging-2026' ||
    typeof env.STAGING_TEST_PASSWORD !== 'string' || env.STAGING_TEST_PASSWORD.length < 6) {
  throw new Error('.env.staging.test is not scoped to the approved Staging project.');
}
const password = role === 'manager-notification'
  ? env.STAGING_NOTIFICATION_MANAGER_PASSWORD
  : env.STAGING_TEST_PASSWORD;
if (typeof password !== 'string' || password.length < (role === 'manager-notification' ? 8 : 6)) {
  throw new Error('The selected Staging test account has no valid private password.');
}
const filePath = path.join(os.tmpdir(), `rentflow-staging-test-defines-${process.pid}.json`);
const config = {
  FIREBASE_ENV: 'staging',
  API_BASE_URL: 'https://rentflow-backend-staging.vercel.app',
  HYBRID_BILLING_API: 'true',
  STAGING_TEST_AUTH_ENABLED: 'true',
  STAGING_TEST_AUTH_ROLE: role,
  STAGING_TEST_AUTH_EMAIL: email,
  STAGING_TEST_AUTH_PASSWORD: password,
  ...(role === 'owner' && env.STAGING_NOTIFICATION_MANAGER_PASSWORD
    ? { STAGING_NOTIFICATION_MANAGER_PASSWORD: env.STAGING_NOTIFICATION_MANAGER_PASSWORD }
    : {}),
};
fs.writeFileSync(filePath, JSON.stringify(config), { mode: 0o600, flag: 'wx' });

try {
  const command = [
    'test', 'integration_test/staging_live_session_acceptance_test.dart',
    '-d', device, `--dart-define-from-file=${filePath}`,
    ...defines.map((value) => `--dart-define=${value}`),
  ];
  const result = spawnSync('flutter', command, {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, FIREBASE_PROJECT_ID: 'rentflow-staging-2026' },
  });
  const output = `${result.stdout || ''}${result.stderr || ''}`.split(password).join('[REDACTED]');
  process.stdout.write(output);
  if (result.error) throw result.error;
  process.exitCode = result.status ?? 1;
} finally {
  fs.rmSync(filePath, { force: true });
}
