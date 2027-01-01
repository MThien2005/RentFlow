# payOS final acceptance — 2026-12-30

## Status

**Staging real-payment acceptance: PASS. Backend Production deployment: READY. Production payOS channel: NOT CONNECTED.** Production has no payOS Owner credentials, payment link, or test transaction. The Owner will connect a dedicated Production payOS channel in the app. Do not move a shared channel callback without confirming it is dedicated to RentFlow.

## Staging payment evidence

- Firebase project: `rentflow-staging-2026`.
- Backend: `https://rentflow-backend-staging.vercel.app`.
- Existing real Staging payment order: `492243288`, 10,000 VND. No payment link or transaction was created during this final acceptance.
- Firestore previously verified exactly one successful PAYOS transaction; invoice total and paid are 10,000 VND, remaining is 0, state is `PAID`, and contract unpaid summary is zero.
- The final AppRouter test reads the signed-in user's real Staging Auth session and Firestore data, checks Backend `/api/auth/me`, and opens invoice detail with real repositories.
- iPhone 17 Pro Owner: PASS. Sees paid state, 10,000 VND and zero remaining, online method label, no cash-confirm action; dashboard revenue includes at least this invoice's 10,000 VND; the online-payment notification appears in the Owner notification page.
- iPhone 17 Tenant: PASS. Sees the same paid invoice, amount, zero remaining and online method; the payment action is absent; the online-payment notification appears in the Tenant notification page.
- Owner and Tenant Staging apps were launched with the explicit Staging project/backend flags after the integration tests. The authenticated dashboards rendered on both devices. No Production app or data was involved.
- The Owner/Tenant invoice detail now uses Firestore-backed invoice streams and cancels subscriptions when disposed. Initial live snapshots were observed on both devices. A new PAID transition was not triggered because the user prohibited another real transaction.

## Code changes in this final pass

- `backend/src/services/payos.service.js`: added persistent per-Owner throttling for connecting/verifying a channel (5 requests per 60 seconds), and persistent per-Owner/per-invoice throttling for checkout cancellation (10 per 60 seconds).
- `backend/test/payos.integration.test.js`: added regression coverage for service wiring and Firestore transaction enforcement of the persistent channel limiter.
- `lib/features/bill/data/repositories/firestore_owner_invoice_repository.dart`: corrected an unnecessary interpolation brace flagged by analyzer.
- `integration_test/payos_paid_staging_acceptance_test.dart`: checks Owner revenue and both Owner/Tenant notification screens in addition to paid invoice/detail assertions.
- Updated `backend/README.md`, `docs/api/hybrid-backend.md`, `lib/ARCHITECTURE.md`, `docs/production/payos-production-operations.md`, and `docs/security/payos-api-security-audit-2026-12-30.md`.

## Final regression

- Flutter suite: **193/193 PASS**.
- Backend on fresh Auth + Firestore Emulators: **79/79 PASS**.
- Firestore Rules candidate: **131/131 PASS**, loaded by `firebase emulators:exec` from the exact candidate config.
- Owner AppRouter integration on iPhone 17 Pro: **PASS**.
- Tenant AppRouter integration on iPhone 17: **PASS**.
- `flutter analyze`: **PASS**.
- Node syntax check over `backend/src` and `backend/test`: **PASS**.
- Production dependency audit (`npm audit --omit=dev --audit-level=low`): **0 vulnerabilities**.
- `git diff --check`: **PASS**.
- An early new limiter test failed because it assumed an emulator/time window and omitted the `randomUUID` import. The test was corrected to use an isolated persistent-limit scope plus a service-call spy; the final run passed 79/79. Neither failure was counted as PASS.

## Production release

- Vercel project explicitly selected: `rentflow-backend-production` in scope `rent-flow15`. The working directory's local Vercel link was Staging, so deploy used an explicit Production project target.
- Latest deployment: `dpl_BGLUG1YykKmeDtS5H55YTEKhRurV`, URL `https://rentflow-backend-production-9gmg50zpd-rent-flow15.vercel.app`, target Production, status READY. Alias: `https://rentflow-backend-production.vercel.app`.
- Deploy-source manifest: 37 files (`index.js`, `src/**/*.js`, package manifests/lockfile, `vercel.json`), SHA-256 `04cc964342ae0e7103ec1869e77ad10fc6851e4d2dbd84626b4fc9db4a774719`.
- Post-deploy: `/api/health/ready` HTTP 200, Firestore ready, writes enabled, environment Production; `/api/health/payos` reports keyring/webhook/return/cancel configured as booleans; return and cancel endpoints HTTP 200; unauthenticated Owner channel endpoint HTTP 401.
- No payOS webhook was registered/switched after deploy; no Production Owner channel was connected; no Production payment link or transaction was created.
- Production Ruleset remains `340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`. Exact-byte backup: `docs/firebase/backups/rentflow-2026-340dbb1e-3018-4c96-a32d-30c5d80a9951-20261230T143053Z.rules`.
- Local Rules candidate SHA-256 `11213f94609b4477ce379796132b982ed3c4663089a19843cbb4e08e52224de2`; executable 219,741 bytes (36,259 below Firebase's 256,000-byte ceiling). The only diff from live Rules tightens `TenantLinkInvitations` to require an active `contract_id`. A read-only Production inventory found **one pending invitation without `contract_id`**, so deploying this candidate now could strand that real pending invitation. No Rules deployment or document edit was performed; this is a deliberate safety hold unrelated to the payOS Backend release.
- Production AES-256 keyring and callback secrets exist only in Vercel Production Secrets and were not printed or copied from Staging. Existing WIF and Firebase project `rentflow-2026` were retained.

## Security residuals / limits

- No Critical or High issue was found in the source/tests covered by this review. This is not a claim of absolute security or an external penetration test.
- **Medium:** generic IP rate limiting is process-local on Vercel. Sensitive payment operations have persistent account/invoice Firestore limits and idempotency/locks, but global IP quota needs shared state before meaningful traffic growth.
- **Medium operational:** payOS webhook confirmation can replace the callback configured on a provider channel. Production Owner must use a RentFlow-dedicated channel or intentionally approve callback replacement. Staging/Production provider channels were not switched in this pass.
- **Low operational:** provider-confirmed payments that cannot safely allocate (cancelled invoice, total mismatch, overpayment) are retained for reconciliation; no automatic refund occurs.
- Realtime listeners were verified by initial live snapshots; a PAID transition was not induced in the final pass because no second real payment was authorized.
- Closing/reopening was checked by starting the Staging app on both Simulators after the integration test ended; both authenticated dashboards rendered. No token or credential was read from logs.

## Next safe operator action

1. Owner opens Production **Thiết lập thanh toán online** and connects a payOS channel dedicated to RentFlow. The connection invokes payOS webhook confirmation, which may replace that channel's previous callback.
2. Verify the displayed bank account and connection status before enabling online payments.
3. Do not create a Production payment link or transact until the Owner explicitly chooses to perform a real payment acceptance.

No Rules deployment, migration, Production business-data write, Git commit, or push was performed in this pass.

## Production Simulator handoff — 2026-12-30

- Read-only Staging payOS order inventory: one order, `PAID`; zero active/uncertain orders; zero reconciliation-required orders; one PAYOS transaction with `SUCCESS`.
- Rechecked Production Backend readiness (Firestore ready, writes enabled, `environment=production`) and payOS readiness (keyring and callback configuration booleans true).
- Verified the live Rules backup SHA still equals `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`. It contains no explicit match for `OwnerPayOSChannels`, `PayOSPaymentOrders`, `PayOSInvoiceLocks`, or `PayOSRateLimits`; Firestore's default deny therefore blocks Client SDK access. `PaymentTransactions` is scoped for reads and denies all Client SDK writes.
- Stopped the two Staging Flutter sessions. Started both Simulators with plain `flutter run` and no dart-defines: iPhone 17 Pro Owner dashboard restored with `rentflow-2026` (runtime log showed the Production project), iPhone 17 Tenant dashboard restored from its Production session. Both are interactive with the default API URL `https://rentflow-backend-production.vercel.app` from `FirebaseEnvironment`.
- No credentials were copied, no webhook was switched by us, and no payment link or transaction was created. Owner will manually confirm the webhook transfer from the Production setup UI.
