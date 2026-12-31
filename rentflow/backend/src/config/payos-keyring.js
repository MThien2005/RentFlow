"use strict";

function loadPayosKeyring(env = process.env) {
  const activeKeyId = env.PAYOS_CREDENTIAL_ACTIVE_KEY_ID;
  const serialized = env.PAYOS_CREDENTIAL_KEYRING_JSON;
  if (typeof activeKeyId !== "string" || !/^[a-zA-Z0-9_-]{1,32}$/.test(activeKeyId) ||
      typeof serialized !== "string" || !serialized) {
    throw configurationError();
  }
  let source;
  try { source = JSON.parse(serialized); } catch (_) { throw configurationError(); }
  if (!source || typeof source !== "object" || Array.isArray(source)) throw configurationError();
  const keys = new Map();
  for (const [keyId, encoded] of Object.entries(source)) {
    if (!/^[a-zA-Z0-9_-]{1,32}$/.test(keyId) || typeof encoded !== "string") throw configurationError();
    const key = Buffer.from(encoded, "base64");
    if (key.length !== 32 || key.toString("base64") !== encoded) throw configurationError();
    keys.set(keyId, key);
  }
  if (!keys.has(activeKeyId)) throw configurationError();
  return Object.freeze({ activeKeyId, getKey: (keyId) => keys.get(keyId) || null });
}

function configurationError() {
  const error = new Error("PayOS credential encryption is unavailable.");
  error.status = 503;
  error.code = "PAYOS_ENCRYPTION_NOT_CONFIGURED";
  return error;
}

module.exports = { loadPayosKeyring };
