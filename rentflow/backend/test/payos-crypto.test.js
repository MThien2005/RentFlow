"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const {
  decryptPayosCredentials,
  encryptPayosCredentials,
  createPayosWebhookSignature,
  verifyPayosWebhookSignature,
} = require("../src/services/payos-crypto");
const { createPayosClient, requirePayosCheckoutUrl, requireHttpsReturnUrl } = require("../src/services/payos-provider");

test("Owner channel credentials are AES-GCM encrypted and round-trip only with the hosting key", () => {
  const key = Buffer.alloc(32, 0x31);
  const credentials = {
    clientId: "client-id-test-123456",
    apiKey: "api-key-test-123456789",
    checksumKey: "checksum-test-123456789",
  };
  const envelope = encryptPayosCredentials(credentials, key, "k1", "owner-a");
  assert.equal(JSON.stringify(envelope).includes(credentials.apiKey), false);
  assert.equal(JSON.stringify(envelope).includes(credentials.checksumKey), false);
  assert.deepEqual(decryptPayosCredentials(envelope, key, "owner-a"), credentials);
  assert.throws(() => decryptPayosCredentials(envelope, key, "owner-b"));
  assert.throws(() => decryptPayosCredentials(envelope, Buffer.alloc(32, 0x32), "owner-a"));
});

test("credential envelope tampering and invalid key sizes fail closed", () => {
  const key = Buffer.alloc(32, 0x41);
  const envelope = encryptPayosCredentials({
    clientId: "client-id-test-123456",
    apiKey: "api-key-test-123456789",
    checksumKey: "checksum-test-123456789",
  }, key, "k1", "owner-a");
  const tampered = { ...envelope, ciphertext: `${envelope.ciphertext[0] === 'A' ? 'B' : 'A'}${envelope.ciphertext.slice(1)}` };
  assert.throws(() => decryptPayosCredentials(tampered, key, "owner-a"));
  assert.throws(() => encryptPayosCredentials({
    clientId: "client-id-test-123456", apiKey: "api-key-test-123456789",
    checksumKey: "checksum-test-123456789",
  }, Buffer.alloc(31), "k1", "owner-a"), /exactly 32 bytes/);
  assert.throws(() => encryptPayosCredentials({
    clientId: "client-id-test-123456", apiKey: "api-key-test-123456789",
    checksumKey: "checksum-test-123456789",
  }, key, "bad key id", "owner-a"));
});

test("webhook HMAC verifies canonical signed data and rejects tampering, bad signature, or malformed input", () => {
  const secret = "synthetic-checksum-key-for-unit-tests";
  const data = { orderCode: 2712, amount: 125000, description: "rent", reference: "provider-ref" };
  const signature = createPayosWebhookSignature(data, secret);
  assert.equal(verifyPayosWebhookSignature(data, signature, secret), true);
  assert.equal(verifyPayosWebhookSignature({ ...data, amount: 1 }, signature, secret), false);
  assert.equal(verifyPayosWebhookSignature(data, signature, "other-checksum-key"), false);
  assert.equal(verifyPayosWebhookSignature(data, "no", secret), false);
  assert.equal(verifyPayosWebhookSignature(null, signature, secret), false);
});

test("webhook signature treats null values as empty and is order-independent", () => {
  const secret = "synthetic-checksum-key-for-unit-tests";
  const signature = createPayosWebhookSignature({ b: null, a: "x" }, secret);
  assert.equal(verifyPayosWebhookSignature({ a: "x", b: "" }, signature, secret), true);
});

test("webhook signature recursively sorts item fields without sorting item order", () => {
  const secret = "synthetic-checksum-key-for-unit-tests";
  const data = { items: [{ z: 2, a: 1 }, { b: 3, a: 4 }] };
  const signature = createPayosWebhookSignature(data, secret);
  assert.equal(verifyPayosWebhookSignature({ items: [{ a: 1, z: 2 }, { a: 4, b: 3 }] }, signature, secret), true);
  assert.equal(verifyPayosWebhookSignature({ items: [{ a: 4, b: 3 }, { a: 1, z: 2 }] }, signature, secret), false);
});

test("official SDK client uses fixed HTTPS payOS origin and disables create retries", () => {
  const client = createPayosClient({
    clientId: "synthetic-client-id",
    apiKey: "synthetic-api-key-123",
    checksumKey: "synthetic-checksum-key-123",
  });
  assert.equal(client.baseURL, "https://api-merchant.payos.vn");
  assert.equal(client.maxRetries, 0);
  assert.equal(typeof client.paymentRequests.create, "function");
  assert.equal(typeof client.paymentRequests.get, "function");
  assert.equal(typeof client.webhooks.verify, "function");
});

test("provider URL validation rejects untrusted checkout and non-HTTPS return URLs", () => {
  assert.equal(requirePayosCheckoutUrl("https://pay.payos.vn/web/abc"), "https://pay.payos.vn/web/abc");
  assert.throws(() => requirePayosCheckoutUrl("https://evil.example/pay"), /PAYOS_CHECKOUT_URL_INVALID/);
  assert.throws(() => requirePayosCheckoutUrl("https://user:pass@pay.payos.vn/web/abc"), /PAYOS_CHECKOUT_URL_INVALID/);
  assert.throws(() => requireHttpsReturnUrl("rentflow://payment/return"), /PAYOS_RETURN_URL_INVALID/);
  assert.equal(requireHttpsReturnUrl("https://rentflow.example/payment/return"), "https://rentflow.example/payment/return");
});
