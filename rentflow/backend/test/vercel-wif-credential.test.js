'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {
  configureVercelWifAdc,
  createVercelWifMiddleware,
} = require('../src/config/vercel-wif-credential');

const env = {
  RENTFLOW_ENV: 'staging',
  FIREBASE_PROJECT_ID: 'rentflow-staging-2026',
  GCP_PROJECT_NUMBER: '123456789012',
  GCP_SERVICE_ACCOUNT_EMAIL: 'rentflow-staging@rentflow-staging-2026.iam.gserviceaccount.com',
  GCP_WORKLOAD_IDENTITY_POOL_ID: 'vercel-staging',
  GCP_WORKLOAD_IDENTITY_POOL_PROVIDER_ID: 'vercel-staging',
};

test('Vercel ADC uses keyless external account JSON and refreshes the OIDC subject token', async (t) => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'rentflow-wif-test-'));
  const originalCredentialPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  t.after(() => {
    if (originalCredentialPath === undefined) delete process.env.GOOGLE_APPLICATION_CREDENTIALS;
    else process.env.GOOGLE_APPLICATION_CREDENTIALS = originalCredentialPath;
    fs.rmSync(directory, { recursive: true, force: true });
  });
  let audienceSeen;
  const configuration = configureVercelWifAdc(env, {
    directory,
    async getVercelOidcToken(options) {
      audienceSeen = options.audience;
      return 'synthetic-oidc-token'.padEnd(140, 'x');
    },
  });
  const adc = JSON.parse(fs.readFileSync(configuration.credentialFile, 'utf8'));
  assert.equal(adc.type, 'external_account');
  assert.equal(adc.subject_token_type, 'urn:ietf:params:oauth:token-type:jwt');
  assert.equal(adc.token_url, 'https://sts.googleapis.com/v1/token');
  assert.equal(adc.credential_source.file, configuration.subjectTokenFile);
  assert.equal('private_key' in adc, false);
  assert.equal(process.env.GOOGLE_APPLICATION_CREDENTIALS, configuration.credentialFile);

  await configuration.refreshSubjectToken();
  assert.equal(audienceSeen, configuration.audience);
  assert.equal(fs.readFileSync(configuration.subjectTokenFile, 'utf8').length, 140);
});

test('WIF middleware fails closed when Vercel cannot issue the short-lived token', async () => {
  let status;
  let body;
  let nextCalled = false;
  const middleware = createVercelWifMiddleware({
    async refreshSubjectToken() { throw new Error('private identity detail'); },
  });
  await middleware({}, {
    status(value) { status = value; return this; },
    json(value) { body = value; return this; },
  }, () => { nextCalled = true; });
  assert.equal(status, 503);
  assert.equal(body.error.code, 'IDENTITY_UNAVAILABLE');
  assert.equal(JSON.stringify(body).includes('private identity detail'), false);
  assert.equal(nextCalled, false);
});
