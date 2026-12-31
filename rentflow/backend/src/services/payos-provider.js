"use strict";

const { PayOS } = require("@payos/node");

const PAYOS_ORIGIN = "https://api-merchant.payos.vn";

function createPayosClient(credentials, { timeout = 12_000 } = {}) {
  if (!credentials ||
      ![credentials.clientId, credentials.apiKey, credentials.checksumKey].every(
        (value) => typeof value === "string" && value.length >= 8 && value.length <= 4096,
      )) {
    throw new TypeError("PayOS channel credentials are incomplete.");
  }
  return new PayOS({
    clientId: credentials.clientId,
    apiKey: credentials.apiKey,
    checksumKey: credentials.checksumKey,
    baseURL: PAYOS_ORIGIN,
    timeout,
    // A timed-out create must be reconciled by orderCode. Automatic retries
    // could submit a second provider request without knowing the first result.
    maxRetries: 0,
    logLevel: "off",
  });
}

function requirePayosCheckoutUrl(value) {
  let url;
  try { url = new URL(value); } catch (_) { throw new Error("PAYOS_CHECKOUT_URL_INVALID"); }
  if (url.protocol !== "https:" || url.hostname !== "pay.payos.vn" || url.username || url.password ||
      url.port || url.hash) {
    throw new Error("PAYOS_CHECKOUT_URL_INVALID");
  }
  return url.toString();
}

function requireHttpsReturnUrl(value) {
  let url;
  try { url = new URL(value); } catch (_) { throw new Error("PAYOS_RETURN_URL_MISSING"); }
  if (url.protocol !== "https:" || url.username || url.password || url.hash) {
    throw new Error("PAYOS_RETURN_URL_INVALID");
  }
  return url.toString();
}

module.exports = { createPayosClient, requirePayosCheckoutUrl, requireHttpsReturnUrl, PAYOS_ORIGIN };
