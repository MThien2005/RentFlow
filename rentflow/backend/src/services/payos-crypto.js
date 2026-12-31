"use strict";

const { createCipheriv, createDecipheriv, createHmac, timingSafeEqual } = require("node:crypto");

const ENVELOPE_VERSION = 1;
const CREDENTIAL_FIELDS = Object.freeze(["clientId", "apiKey", "checksumKey"]);

/** Encrypts Owner-specific provider credentials before persistence. The key is
 * supplied by the hosting secret manager and must never be stored in Firestore. */
function encryptPayosCredentials(credentials, key, keyId, ownerId) {
  validateKey(key);
  if (typeof keyId !== "string" || !/^[a-zA-Z0-9_-]{1,32}$/.test(keyId)) {
    throw new TypeError("A valid encryption key id is required.");
  }
  validateOwnerId(ownerId);
  const normalized = normalizeCredentials(credentials);
  const iv = require("node:crypto").randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", key, iv);
  cipher.setAAD(Buffer.from(`rentflow-payos:v${ENVELOPE_VERSION}:${keyId}:${ownerId}`, "utf8"));
  const ciphertext = Buffer.concat([
    cipher.update(JSON.stringify(normalized), "utf8"), cipher.final(),
  ]);
  return Object.freeze({
    version: ENVELOPE_VERSION,
    keyId,
    iv: iv.toString("base64url"),
    ciphertext: ciphertext.toString("base64url"),
    tag: cipher.getAuthTag().toString("base64url"),
  });
}

function decryptPayosCredentials(envelope, key, ownerId) {
  validateKey(key);
  validateOwnerId(ownerId);
  if (!envelope || envelope.version !== ENVELOPE_VERSION ||
      typeof envelope.keyId !== "string" ||
      !/^[a-zA-Z0-9_-]{1,32}$/.test(envelope.keyId) ||
      !isCanonicalBase64Url(envelope.iv, 16) ||
      !isCanonicalBase64Url(envelope.tag, 22) ||
      !isCanonicalBase64Url(envelope.ciphertext, 8)) {
    throw new TypeError("Encrypted payment credentials are malformed.");
  }
  const decipher = createDecipheriv("aes-256-gcm", key, Buffer.from(envelope.iv, "base64url"));
  decipher.setAAD(Buffer.from(`rentflow-payos:v${ENVELOPE_VERSION}:${envelope.keyId}:${ownerId}`, "utf8"));
  decipher.setAuthTag(Buffer.from(envelope.tag, "base64url"));
  const plaintext = Buffer.concat([
    decipher.update(Buffer.from(envelope.ciphertext, "base64url")), decipher.final(),
  ]).toString("utf8");
  return normalizeCredentials(JSON.parse(plaintext));
}

/** Verifies the payment-requests webhook signature per payOS' documented
 * alphabetically sorted key=value HMAC-SHA256 canonicalization. */
function verifyPayosWebhookSignature(data, signature, checksumKey) {
  if (!data || typeof data !== "object" || Array.isArray(data) ||
      typeof signature !== "string" || !/^[a-fA-F0-9]{64}$/.test(signature) ||
      typeof checksumKey !== "string" || checksumKey.length < 1 || checksumKey.length > 4096) {
    return false;
  }
  const canonical = canonicalWebhookData(data);
  const expected = createHmac("sha256", checksumKey).update(canonical, "utf8").digest();
  const supplied = Buffer.from(signature, "hex");
  return supplied.length === expected.length && timingSafeEqual(supplied, expected);
}

function createPayosWebhookSignature(data, checksumKey) {
  if (!data || typeof data !== "object" || Array.isArray(data) ||
      typeof checksumKey !== "string" || checksumKey.length < 1 || checksumKey.length > 4096) {
    throw new TypeError("Webhook data and checksum key are required.");
  }
  const canonical = canonicalWebhookData(data);
  return createHmac("sha256", checksumKey).update(canonical, "utf8").digest("hex");
}

function normalizeCredentials(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new TypeError("Payment credentials are required.");
  }
  const result = {};
  for (const field of CREDENTIAL_FIELDS) {
    const entry = value[field];
    if (typeof entry !== "string" || entry.length < 8 || entry.length > 4096 || entry.trim() !== entry) {
      throw new TypeError("Payment credentials are malformed.");
    }
    result[field] = entry;
  }
  return result;
}

function validateKey(key) {
  if (!Buffer.isBuffer(key) || key.length !== 32) {
    throw new TypeError("PAYOS_ENCRYPTION_KEY must decode to exactly 32 bytes.");
  }
}

function validateOwnerId(ownerId) {
  if (typeof ownerId !== "string" || !/^[^/]{1,150}$/.test(ownerId)) {
    throw new TypeError("A valid Owner id is required for credential encryption.");
  }
}

function canonicalWebhookData(data) {
  return Object.keys(data).sort().map((field) => {
    const value = data[field];
    if (value == null || value === "null" || value === "undefined") return `${field}=`;
    if (Array.isArray(value)) {
      return `${field}=${JSON.stringify(value.map(sortNestedObject))}`;
    }
    if (typeof value === "object") return `${field}=${JSON.stringify(sortNestedObject(value))}`;
    return `${field}=${String(value)}`;
  }).join("&");
}

function sortNestedObject(value) {
  if (Array.isArray(value)) return value.map(sortNestedObject);
  if (!value || typeof value !== "object") return value;
  return Object.keys(value).sort().reduce((result, key) => {
    result[key] = sortNestedObject(value[key]);
    return result;
  }, {});
}

function isCanonicalBase64Url(value, minLength) {
  return typeof value === "string" && value.length >= minLength && value.length <= 12_000 &&
    /^[A-Za-z0-9_-]+$/.test(value) && Buffer.from(value, "base64url").toString("base64url") === value;
}

module.exports = {
  CREDENTIAL_FIELDS,
  decryptPayosCredentials,
  encryptPayosCredentials,
  createPayosWebhookSignature,
  verifyPayosWebhookSignature,
};
