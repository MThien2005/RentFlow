'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { randomBytes } = require('node:crypto');
const { getVercelOidcToken } = require('@vercel/oidc');

let activeConfiguration;

/**
 * Configure ADC using a short-lived Vercel OIDC subject token file. Google
 * Auth exchanges it with STS and impersonates the project-scoped service
 * account. The files live under /tmp and contain no service-account key.
 */
function configureVercelWifAdc(env = process.env, dependencies = {}) {
  const projectNumber = required(env, 'GCP_PROJECT_NUMBER');
  const serviceAccountEmail = required(env, 'GCP_SERVICE_ACCOUNT_EMAIL');
  const poolId = required(env, 'GCP_WORKLOAD_IDENTITY_POOL_ID');
  const providerId = required(env, 'GCP_WORKLOAD_IDENTITY_POOL_PROVIDER_ID');
  const audience = env.GCP_AUDIENCE ||
    `https://iam.googleapis.com/projects/${projectNumber}/locations/global/` +
    `workloadIdentityPools/${poolId}/providers/${providerId}`;
  const directory = dependencies.directory || os.tmpdir();
  const safeName = `rentflow-${env.RENTFLOW_ENV || 'hosted'}-${process.pid}`;
  const credentialFile = path.join(directory, `${safeName}-adc.json`);
  const subjectTokenFile = path.join(directory, `${safeName}-oidc-token`);
  const credentialConfig = {
    type: 'external_account',
    audience: `//iam.googleapis.com/projects/${projectNumber}/locations/global/` +
      `workloadIdentityPools/${poolId}/providers/${providerId}`,
    subject_token_type: 'urn:ietf:params:oauth:token-type:jwt',
    token_url: 'https://sts.googleapis.com/v1/token',
    service_account_impersonation_url:
      `https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/` +
      `${encodeURIComponent(serviceAccountEmail)}:generateAccessToken`,
    credential_source: { file: subjectTokenFile },
  };
  fs.writeFileSync(credentialFile, JSON.stringify(credentialConfig), { mode: 0o600 });
  process.env.GOOGLE_APPLICATION_CREDENTIALS = credentialFile;
  const oidcTokenProvider = dependencies.getVercelOidcToken || getVercelOidcToken;

  activeConfiguration = Object.freeze({
    audience,
    credentialFile,
    subjectTokenFile,
    async refreshSubjectToken() {
      const token = await oidcTokenProvider({ audience });
      if (typeof token !== 'string' || token.length < 100) {
        throw new Error('Vercel did not provide a valid short-lived OIDC token.');
      }
      const temporary = `${subjectTokenFile}.${randomBytes(8).toString('hex')}`;
      fs.writeFileSync(temporary, token, { mode: 0o600 });
      fs.renameSync(temporary, subjectTokenFile);
    },
  });
  return activeConfiguration;
}

function createVercelWifMiddleware(configuration = activeConfiguration) {
  if (!configuration) throw new Error('Vercel workload identity is not configured.');
  return async function refreshVercelWifSubjectToken(_req, res, next) {
    try {
      await configuration.refreshSubjectToken();
      next();
    } catch {
      res.status(503).json({
        success: false,
        error: { code: 'IDENTITY_UNAVAILABLE', message: 'Backend identity is temporarily unavailable.' },
      });
    }
  };
}

function required(env, name) {
  const value = env[name];
  if (typeof value !== 'string' || value.trim() === '') {
    throw new Error(`${name} is required for Vercel workload identity.`);
  }
  return value.trim();
}

module.exports = { configureVercelWifAdc, createVercelWifMiddleware };
