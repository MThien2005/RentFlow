# payOS security audit and implementation checkpoint — 2026-12-30

## Baseline confirmed

- payOS is not implemented in the existing app/backend: Tenant “Thanh toán ngay” is a placeholder; Owner setup is static; billing routes have no provider/webhook route.
- Production Rules backup SHA-256: `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
- Current local/Staging Rules candidate SHA-256: `11213f94609b4477ce379796132b982ed3c4663089a19843cbb4e08e52224de2`.
- Source diff between those exact files is limited to active-contract constraints on TenantLinkInvitations. Invoice, InvoiceDetails, PaymentTransactions and ContractBillingSummaries blocks do not differ. No Rules file was edited or deployed in this task.
- Production Backend deployment baseline reported by Owner: `dpl_FqenD6ceDLRwvGfj3rVnxtzfGMf5`.
- No provider key, owner credential, Firebase secret or Vercel environment value was read into logs or written to source.

## Work completed in this task

1. Added independent source review at `docs/security/payos-api-security-audit-2026-12-30.md` with OWASP API Security Top 10 coverage, findings, source locations and release gate.
2. Added crypto primitives in `backend/src/services/payos-crypto.js`: AES-256-GCM credential envelope with key id and Owner ID as authenticated data, plus constant-time HMAC-SHA256 signature verification using recursively sorted nested fields. This is a reusable security layer only; it is not connected to routes or persistence and must not be described as a complete integration.
3. Added seven unit/attack tests in `backend/test/payos-crypto.test.js`: ciphertext confidentiality/round-trip, cross-Owner/wrong-key/tamper/invalid-key rejection, invalid/tampered HMAC rejection, canonical ordering/null handling/nested array ordering, SDK client construction and provider URL allowlisting.
4. Added official SDK dependency `@payos/node@2.0.6` and a fixed-origin, no-retry SDK wrapper in `backend/src/services/payos-provider.js`. These are not yet used by a payment endpoint.
5. Corrected stale Owner setup copy so it no longer says RentFlow has no backend; it now accurately says payOS itself has not been implemented.
6. Updated the matching Owner setup widget assertion.

## Current test state

- Targeted Flutter widget suite `test/features/dashboard_owner/owner_more_page_test.dart`: PASS.
- Full Flutter suite: PASS, 189 tests.
- `flutter analyze`: PASS.
- `git diff --check`: PASS at last check.
- Targeted Backend payOS crypto/provider suite: PASS, 7/7.
- Full Backend suite after crypto/provider changes: PASS, 69/69, under Firebase Auth + Firestore Emulator with explicit config loading `firestore.hybrid.contract-termination.proposed.rules`. The final run passed with the expected `development` runtime label. No emulator “rules missing/default open” warning occurred.
- Rules regression was not rerun: Rules were not changed. Staging emulator is explicitly configured to load the current candidate for backend integration tests; no open-rules fallback was accepted.
- No payOS live provider call, Staging provider call, checkout link or real money transfer was performed.

## Security findings / severity

- Medium: payOS workflow is absent, so setup/checkout/webhook and their auth, BOLA, replay, amount, idempotency and financial-integrity controls are unimplemented, not passed.
- Medium: existing rate limiting is in-memory per process and IP-only (`backend/src/middlewares/rate-limit.middleware.js`); it cannot enforce deployment-wide payment quotas on serverless instances. Payment endpoints need durable per-owner/per-invoice caps and idempotency in transactional storage.
- No Critical or High payOS flaw was evidenced in an implementation because no implementation exists. This is not a security certification.

## Hard blockers to live end-to-end

- Official payOS docs state there is no sandbox; provider tests run on its production API and bank transfers are real. Owner explicitly prohibited real-money tests absent confirmation.
- No Owner payOS channel credentials have been provisioned through a secure owner flow, and no backend encryption-key configuration or credential rotation procedure has been connected to hosting. The crypto unit test uses synthetic test-only values.
- A synthetic signed webhook can test local code but cannot prove provider delivery, provider settlement or reconciliation against a real payment.

## Next work

1. Continue by implementing Owner credential setup and encrypted server-side persistence/key rotation, Tenant checkout, canonical invoice-derived amount, active-intent race policy, provider query/reconciliation, signed webhook idempotency and transaction updates; the SDK wrapper is currently not connected to routes.
2. Build Staging attack tests around routes and Firestore transactions; test cross-owner, cross-tenant, tampered amount, cancelled invoice, replay, duplicate webhook and concurrent manual/payOS settlement.
3. Obtain a separate explicit approval before any payOS production transaction. A positive E2E cannot be verified against a sandbox because payOS currently has none.
4. Do not change Firestore Rules to store or expose payment credentials. Keep secrets server-only and do not add plaintext credentials to Firestore/client/local logs.

## Release decision

`PAYOS PRODUCTION: BLOCKED — no payment implementation, no safe provider sandbox, no approved real-money E2E.`

No Production deploy or migration was performed.
