# RentFlow Hybrid Backend — hosting readiness and cutover

## Current state

The code has separate local and hosted runtime paths. Development and tests
require the `demo-rentflow` Auth and Firestore Emulators. Production requires a
non-demo Firebase project, rejects all `*_EMULATOR_HOST` variables and
`GOOGLE_APPLICATION_CREDENTIALS`, and initializes Firebase Admin with
Application Default Credentials. A read-only Production access check using
the current user ADC is now verified below. No dedicated hosting identity or
host resource is configured, and no Production mutation was made.

The Backend owns the following writes:

| Operation | API | Transaction responsibilities |
| --- | --- | --- |
| Issue regular/final invoice | `POST /api/billing/invoices` | Validate role, scope and sources; atomically create invoice/details/summary/notices; idempotent retry |
| Cash payment | `POST /api/billing/invoices/:invoiceId/payments/cash` | Validate balance; atomically create transaction and update invoice/summary/notice |
| Delete unpaid invoice | `DELETE /api/billing/invoices/:invoiceId` | Validate eligibility; remove invoice/details/notices; write audit; decrement summary |
| Termination preview | `GET /api/contracts/:id/termination-preview` | Owner-only verified contract and billing snapshot |
| Contract termination | `POST /api/contracts/:id/terminate` | Recheck billing/deposit/contract/room/lock; update history and Tenant notification atomically |

Contract creation still uses the existing Client SDK and Rules path. Utility
reading and service administration also remain direct. Candidate Rules must
preserve safe contract creation and other supported operations while denying
only the Backend-owned direct write paths.

## Runtime protections implemented in source

- Node.js 26 Active LTS is the declared line (`>=26 <27`); Firebase Admin 14
  requires Node 22 or newer.
- The checked-in `.env.example` is Emulator-only. Production configuration
  belongs in the host environment, not in source control or a developer `.env`.
- Production startup requires `NODE_ENV=production` and a non-demo
  `FIREBASE_PROJECT_ID`, rejects Emulator hosts and key-file configuration, and
  uses ADC. Hosting must attach a dedicated workload identity.
- The server validates `PORT`, binds to loopback locally and `0.0.0.0` in
  hosted mode, applies finite HTTP/header timeouts, and closes connections on
  SIGINT/SIGTERM.
- `/api/health/live` checks liveness. `/api/health/ready` performs a minimal
  Firestore dependency read. Existing health paths remain aliases.
- JSON bodies are capped at 32 KiB; service-level input validation remains in
  place. Logs include request ID, method, status and duration, not tokens,
  request bodies, query values or resource IDs. Central errors return sanitized
  responses.
- An in-memory per-IP limiter defaults to 120 requests/minute and is bounded
  to one process. It is suitable only for one initial instance. Before adding
  replicas, use a shared host facility. `TRUST_PROXY_HOPS=1` is appropriate
  only when a single trusted HTTPS proxy is the sole way to reach the app.
- `API_WRITES_ENABLED=false` pauses API mutations with 503 while reads and
  health checks remain available. Production defaults to paused. This is an
  operational cutover control, not an authorization boundary; Firestore Rules
  must independently deny old-client writes.

Production environment shape (not configured or deployed):

```text
NODE_ENV=production
FIREBASE_PROJECT_ID=<approved project id>
HOST=0.0.0.0
PORT=<provided by host>
TRUST_PROXY_HOPS=1
API_RATE_LIMIT_PER_MINUTE=120
API_WRITES_ENABLED=false
```

Do not set Firebase Emulator hosts or `GOOGLE_APPLICATION_CREDENTIALS` in this
runtime. Do not put a service-account private key in a host secret. HTTPS must
terminate at the selected host or its trusted proxy, and network policy must
prevent bypassing that proxy.

## Cutover plan to rehearse on an isolated staging project

1. Provision an HTTPS host only after cost approval. Attach a dedicated
   workload identity and grant only required Firebase Auth verification and
   Firestore permissions. Verify the project ID and readiness with a staging
   Firebase project before any Production access.
2. Deploy Backend with writes paused. Exercise auth, read-only routes,
   readiness, request limits, timeouts, token rejection and graceful shutdown
   over HTTPS. Keep the app unreachable except through its trusted proxy.
3. Deploy the exact tested Hybrid Rules candidate while API writes remain
   paused. Rules must deny Client SDK writes to invoice, invoice detail,
   payment transaction, invoice deletion audit and contract termination paths.
   Existing clients must receive a safe failure and cannot bypass the API.
   Verify contract creation still succeeds through its intended direct path.
4. Confirm every Backend API mutation returns 503 while paused. Verify Rules
   independently deny direct SDK writes. Take a byte-verified Rules backup and
   a Firestore data export. If either backup fails, stop before migration.
5. Run migration dry-run against every contract and invoice/payment record.
   Check relationships and exact balances. Apply only while affected writes
   remain frozen. Migration locks block invoice issue for each contract; the
   API write pause blocks API mutations while Hybrid Rules deny direct billing,
   payment and termination writes. Contract creation and utility/service writes
   retain their existing Rules paths and are not summary migration writes.
   Verify every summary against its ledger before enabling writes.
6. Distribute the Flutter build with `HYBRID_BILLING_API=true` and the HTTPS
   API URL while Backend writes remain paused. The API client has no direct
   Firestore fallback. After confirming the Ruleset, summaries and client
   build, enable API writes. Old builds remain blocked by Rules regardless of
   the Flutter flag.
7. If rollout fails before any post-migration billing write, pause writes and
   use the guarded migration rollback only when its fingerprint proves the
   summary and ledger are unchanged. If any billing transaction happened,
   rollback must keep Hybrid Rules and summaries and restore a compatible API
   version; never restore Rules that let old clients write without updating
   summaries. Returning to direct writes would require a separately audited
   ledger conversion and Rules release, not an automatic rollback.

The migration tool is Emulator-gated unless an explicit production option is
passed. Production access and deployment are authorized by the current task,
but must remain blocked until the prerequisites below are verified. The
project has not rehearsed the full sequence against a hosted staging identity.
No production deployment is ready.

## Local Emulator command

Use `firebase.hybrid-contract-termination.emulator.json` for Auth and Firestore
ports 9299/8299. Start the Backend with project `demo-rentflow`, the matching
Emulator hosts, and `API_WRITES_ENABLED=true`. Flutter may set
`CONTRACT_BILLING_SUMMARIES=true` and `HYBRID_BILLING_API=true` only for the
Emulator build. The application defaults remain off outside the explicitly
configured test/demo build.

## Readiness verification — 2026-12-26

- Rules regression against this exact Hybrid candidate: **124/124 PASS**.
  The 115-test `demo-rentflow` group used `CONTRACT_RULES=1` and
  `SERVICE_RULES=1`; the 9 maintenance tests used their separate
  `demo-rentflow-maintenance` project. Both Emulator configurations pointed at
  `firestore.hybrid.contract-termination.proposed.rules`.
- Backend: **28/28 PASS** on Auth/Firestore Emulator. Readiness initially
  failed because its probe used Firestore's reserved `__...__` identifier;
  it now reads the valid `RentFlowSystemHealth` collection without writing.
- Flutter unit/widget suite: **164/164 PASS**. Owner invoice AppRouter: **1/1
  PASS** on iPhone 17 Pro with Hybrid Rules and Backend. Owner contract
  termination AppRouter: **1/1 PASS** on iPhone 17 Pro with Hybrid Rules and
  Backend. Tenant invoice AppRouter: **3 PASS, 1 SKIPPED** on iPhone 17; the
  shared Owner-issued invoice case ran and passed. The only remaining skip is
  `LEGACY_PAYMENT_RULES`, whose expected denial of a linked Tenant's own
  payment history is intentionally incompatible with current Hybrid access.
- ContractBillingSummaries Emulator migration suite: **5/5 PASS**, including
  no-write dry run, idempotent apply, guarded rollback, invalid-history lock,
  payment relation mismatch, and concurrent lock behavior.
- The exact paired scenario where Tenant UI on iPhone 17 reads the same
  contract immediately after Owner UI terminates it, then reads history after
  the room is re-let to a different Tenant and is denied the new Tenant's
  records, has **not yet been exercised as one cross-device journey**. Separate
  Owner termination and Tenant invoice flows pass. This is the remaining
  application acceptance gap; do not claim that paired journey passed.
- No Production access, migration, Rules deployment, or Production writes were
  performed. No Rules source changed in this readiness pass. Candidate SHA-256
  remains `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`;
  compiled size remains the previously verified **219,741 bytes**.

## Status

- **APPLICATION READY**: **PARTIAL**. Backend and Flutter source are ready and
  their unit/API/role AppRouter suites pass. The required paired
  Owner-termination → Tenant-history → re-let/privacy UI journey is not yet
  verified.
- **HOSTING READY**: **YES, source-code level**. Environment separation, ADC
  initialization, production Emulator rejection, paused writes, request limits,
  bounded single-instance rate limiting, timeouts, safe logging, health probes,
  and graceful shutdown are implemented and tested. No live host, HTTPS
  ingress, attached service identity/IAM or host-side rehearsal exists; those
  are provisioning and validation steps, not reasons to call the source
  unready for hosting.
- **PRODUCTION CUTOVER READY**: **NO**. No host identity or HTTPS staging
  endpoint is available, no hosted cutover/rollback rehearsal has run, and the
  paired Owner/Tenant lifecycle journey is still missing. Migration and Rules
  procedures are covered on Emulator but have not been run against Production.

## Production deployment attempt — 2026-12-27

The user authorized hosting, migration and deployment subject to the safety
gates above. This attempt passed the read-only Firebase access gate but did
not pass the hosting and staging gates:

- The candidate file `firestore.hybrid.contract-termination.proposed.rules`
  still hashes to
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- A non-secret `gcloud projects describe` check failed. Separately, Admin SDK
  ADC successfully performed a read-only Firestore probe and ADC read the live
  Firebase Rules API. Thus the active Production Ruleset is verified; the
  Google Cloud CLI project-management permission needed to create the hosting
  workload identity is not verified.
- Live Production Ruleset: `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`, source
  size 169,873 bytes. The existing local backup
  `docs/firebase/backups/firestore-production-before-contract-termination-bb41d819-6896-4341-a6c3-d435f5fdf8c8.rules`
  has the same byte length and SHA-256 as the API response. It is a verified
  Rules backup; no Production data export was made.
- The migration script's read-only Production dry-run covered 4 contracts,
  2 invoices and 2 payment transactions: **4/4 valid**, 2 invoices totaling
  10,998,851 VND, 10,998,851 VND paid, zero outstanding, zero unpaid. A
  read-only relationship check covered 2 Properties, 4 Rooms, 5 Tenants, 9
  InvoiceDetails and zero ContractBillingSummaries; it found zero missing
  contract/property/room/tenant/invoice/detail/payment relationships. This is
  a data audit snapshot only; the migration was not applied.
- No hosting account/CLI session or isolated hosted staging project is
  configured. The Emulator is not a substitute for the required hosted staging
  rehearsal. No HTTPS URL or attached workload identity exists.
- No Production Flutter build was made because there is no verified HTTPS API
  URL. The compile-time Hybrid flags remain off by default.
- The Backend and Auth/Firestore Emulators remain running locally for manual
  demo work; they target `demo-rentflow`, not Production.

Hosting constraints checked against current provider documentation:

- Google AI Studio's no-billing Cloud Run Starter Tier is limited to eligible
  accounts and publishing projects from AI Studio Build mode. The documented
  import route is GitHub, which would require a repository sync/push forbidden
  by this task; account eligibility and attaching the required Firebase
  workload identity were not established. See [AI Studio Build mode](https://aistudio.google.com/docs/aistudio-build-mode)
  and [Starter Tier announcement](https://developers.googleblog.com/publish-more-apps-google-ai-studio/).
- Vercel supports Express deployment, Node.js 26 and GCP OIDC. The owner has
  confirmed the current use is an academic, non-commercial demo, which fits the
  Hobby plan's stated personal/non-commercial scope for this phase. This does
  not establish commercial-product suitability for the later product phase.
  See
  [Vercel Hobby terms](https://vercel.com/legal/terms),
  [Express deployment](https://vercel.com/docs/frameworks/backend/express),
  and [GCP OIDC](https://vercel.com/docs/oidc/gcp).
- Firebase's normal Cloud Run integration requires a Cloud Billing account,
  which this task explicitly forbids enabling. See
  [Firebase Hosting with Cloud Run](https://firebase.google.com/docs/hosting/cloud-run).

The user has selected Vercel Hobby for the current non-commercial academic
demo. Keep the later commercial-product hosting decision separate. The intended
Google account must have least-privilege project/IAM permissions for the
project-scoped Vercel workload identity. Do not ask for or copy credentials.
Before any Production migration, take a fresh data backup, rerun the dry-run
while writes are controlled, and rehearse the exact cutover on hosted Staging.

Status before the current hosting attempt: **BLOCKED — read-only Production
baseline and audit verified; hosting identity and hosted staging endpoint were
missing**. No Production data or Rules were changed.

## Current staging and hosting attempt (2026-12-27)

- Re-verified Firebase project IDs `rentflow-2026` and
  `rentflow-staging-2026`; enabled Firestore and Identity Toolkit APIs only in
  Staging, created the native `(default)` Firestore database in `asia-southeast1`
  on the free Standard tier, and created the Staging iOS/Android Firebase app
  registrations. No billing account was attached.
- Deployed only the Hybrid candidate Rules and Auth email/password configuration
  to Staging. Live Staging Ruleset is
  `b738e500-48fa-491a-827e-1d4e1fb05187`; its Rules hash equals
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Provisioned synthetic Staging-only Owner, Manager, Tenant and three contracts
  with no Production data copied. Migration dry-run was 3/3 valid; apply,
  verify and rollback each succeeded on these synthetic records. The staging
  data is back in pre-migration state after rollback.
- Staging Auth sign-in and Backend `/api/auth/me` passed for Owner, Manager and
  Tenant. A direct authenticated Client SDK attempt to create an invoice on
  Staging was denied by Rules (403). These requests used the local Staging API
  process, not a hosted HTTPS deployment.
- Added keyless Vercel OIDC-to-Google WIF credential support and unit tests.
  Backend regression is 31/31 PASS with the exact Emulator project/ports.
- Vercel `whoami` still reports logged out in the workspace shell after the
  user reported login. This blocks creating project-scoped WIF, deploying the
  Staging Backend over HTTPS, running real hosted cross-device acceptance, and
  any safe Production cutover. Re-run `npx --yes vercel@latest login` from
  the backend folder in the same workspace, then verify via a non-printing
  `whoami` status check. No deployment or migration was made to Production.

## Update: Hosted Staging is available (2026-12-27)

The preceding Vercel logout/hosting blockers are historical. Vercel CLI was
subsequently authenticated in the backend workspace, and the Staging-only
Express deployment is live and healthy at
`https://rentflow-backend-staging.vercel.app`. Vercel deployment
`dpl_UkwqgtZbCFXrELzyWx2XSjP3taR1` is READY. Its health/readiness endpoint
reports the `staging` environment and Firestore ready. The deployment uses a
project-scoped, keyless Vercel OIDC → GCP Workload Identity trust binding for
`rentflow-staging-2026`; no service-account key exists.

Hosted HTTPS acceptance has passed synthetic Staging Owner, bills-only Manager
and Tenant authentication; Backend invoice issue and idempotent retry; direct
Client SDK write denial; partial/full cash payment; and Tenant paid-state read.
Backend regression is now **32/32 PASS** with the documented demo Emulator
project and hosts `127.0.0.1:9299` / `127.0.0.1:8299`; Flutter is **164/164
PASS**, analyze and diff check pass. Both iPhone Simulators are booted and the
Staging Flutter build has been started with the hosted API and both summary
flags enabled.

Production cutover remains blocked until both Staging Flutter apps are
confirmed launched/authenticated and the full Owner/Tenant termination path
plus exact lock/migration/Rules/client rollback sequence is rehearsed on
Staging. The prior Production audit and dry-run are historical read-only
results, not a substitute for a fresh pre-migration audit, immutable data
backup, and write-controlled dry-run. No Production migration, Rules deploy,
or feature activation occurred in this continuation.

Both iOS Staging-targeted app builds completed and launched. The synthetic
Staging termination API returned success, and a Staging Tenant Firebase Client
REST session read the ended contract, its invoice/detail, and the termination
notification (all HTTP 200). However, the visible Tenant simulator screen
showed a contract absent from the three-record Staging fixture, while the
Owner dashboard is wired to `MockOwnerDashboardRepository`. The current device
screens therefore do not establish authenticated Staging UI acceptance. The
Production migration dry-run was repeated read-only and remained 4/4 valid;
Production Rules API still reports the verified baseline
`bb41d819-6896-4341-a6c3-d435f5fdf8c8` / SHA-256
`723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
Production data, Rules, and feature flags were not changed.

## Staging environment isolation correction (2026-12-28)

The previous stale-screen and mock-dashboard findings were investigated and
corrected in Flutter. Staging now initializes as the named Firebase app
`rentflow-staging`, and the actual initialized project ID is checked against
`rentflow-staging-2026`. Production remains the default app and must match
`rentflow-2026`; Emulator uses the separate `rentflow-demo` app. App Auth and
Firestore repositories bind through `FirebaseEnvironment.app`. Owner Dashboard
uses Firestore data for initialized environments and has no implicit mock
fallback. A mock repository remains available only when explicitly injected by
tests or the no-Firebase preview path.

Verification on this date: Flutter **165/165**, Backend **32/32** with local
Auth and Firestore Emulators, `flutter analyze` **PASS**, and
`git diff --check` **PASS**. Hosted Staging readiness returns HTTP 200 and
identifies environment `staging`. Both iOS Staging builds are open at a fresh
login screen, confirming app launch and environment separation, but not
authenticated UI acceptance. Candidate Rules SHA remains
`866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.

The Production Google Cloud project can now be described with the current
`gcloud` session. A separate Production Vercel project, Production-scoped
workload identity, immutable data backup, and complete Staging UI/cutover/
rollback rehearsal remain unverified. These are mandatory gates: no
Production migration, Rules deployment, Backend deployment, or summary
activation has occurred. The latest verified Production Rules baseline remains
`bb41d819-6896-4341-a6c3-d435f5fdf8c8` at SHA-256
`723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.

## Live Staging acceptance update — 2026-12-28

The Staging project and hosted API remain isolated at
`rentflow-staging-2026` and `rentflow-backend-staging.vercel.app`. On the
Tenant iPhone 17, the real AppRouter session now loads historical invoices,
shows paid state and termination notifications, and denies direct document
reads and the list query for the replacement Tenant's contract. The completed
suite is `integration_test/staging_live_session_acceptance_test.dart` with the
existing signed-in session and the Staging-only defines file.

This exposed a client compatibility bug: legacy invoice parents store
`issued_at` and legacy detail rows store `name`; current parents can instead
carry embedded line snapshots without duplicated account relationship fields.
The Tenant repository now reads those formats without changing the Rules or
historical documents. Full Flutter regression is **165/165 PASS**,
`flutter analyze` and `git diff --check` pass.

This does not complete the requested cutover rehearsal. The exact hosted
write-freeze, immutable Staging backup, migration apply/verification, old-client
write denial, API write enable, and rollback both before and after a Hybrid
billing transaction have not been exercised as one controlled sequence. The
replacement Tenant profile also has no linked Auth user, so new-Tenant invoice
delivery cannot be proven with the current two signed-in accounts. Keep
Production writes paused; do not migrate or deploy Rules until these gates are
completed.

## Staging legacy invoice deletion update — 2026-12-28

Backend deletion now permits a pre-snapshot invoice with no `detail_ids` or
`detail_count` only when its queried detail documents are complete (maximum
seven), each document's invoice/contract/owner/room/property/Tenant/period
relationship matches the invoice, quantities and prices validate, each signed
line amount is correct, and detail totals equal the invoice total. Otherwise
the delete remains rejected. Backend regression is **33/33 PASS**.

The patch was deployed only to the linked Vercel project
`rentflow-backend-staging` (deployment `dpl_yDzLT1U8vwCNBGMJAMxHbPie1KVe`);
Staging readiness returned `ready`. The Owner on iPhone 17 Pro confirmed
`rfstg_invoice_unpaid` deletion from the actual bill detail UI. Admin SDK then
verified on Staging that the invoice and detail were gone, an
`InvoiceDeletionAuditPointers` record and its matching audit existed, and the
contract summary's unpaid count reached zero. This fixture is now consumed and
must not be reset merely to rerun the same UI action.

Production remains paused. This one successful deletion does not substitute
for the remaining new-invoice UI, linked replacement-account privacy and
write-freeze/cutover/rollback gates above.

## Hosted Staging rehearsal update — 2026-12-28

The hosted Staging API freeze and summary migration were exercised against two
isolated synthetic contracts. Pausing `API_WRITES_ENABLED` returned 503 for a
mutation. Staging Rules API readback confirmed ruleset
`b738e500-48fa-491a-827e-1d4e1fb05187`, SHA-256
`866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.

The pre-write rollback removed only the newly migrated summary. The post-write
rollback was refused after the real Manager AppRouter/HTTPS invoice issue;
the invoice and summary remained consistent (one unpaid invoice, 6,575,000
VND outstanding). The exact rehearsal lock was removed only after an Admin
transaction rechecked the ledger/summary pair. Staging writes were restored
and readiness is healthy. After a Hybrid transaction, rollback is fix-forward;
deleting summaries or returning to Rules that permit legacy direct writes is
unsafe.

The production read-only preflight still sees legacy Ruleset
`bb41d819-6896-4341-a6c3-d435f5fdf8c8` / SHA-256
`723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`; Hybrid
candidate is not deployed. Production migration dry-run is 4/4 valid, with no
outstanding balance. Production Backend writes remain paused. The remaining
acceptance gate is authenticated old-Tenant UI/SDK verification against the
now-existing new invoice and details. Current ADC cannot mint a custom Auth
token and service-account impersonation is unavailable, so the existing Tenant
must sign back into iPhone 17 without sharing credentials. Production Backend
source parity is also not proven because Vercel deployment metadata has no
source commit.

## Production cutover completed — 2026-12-29

This later continuation supersedes the earlier dated `BLOCKED` status above.
Staging credentials were rotated for four demo accounts without changing UIDs
or business records. `.env.staging.test` is Git-ignored, mode `0600`, and is
consumed only by `scripts/run_staging_integration_test.js`; it is not included
in a Production build.

### Staging acceptance and rehearsal

- Owner invoice creation/payment, Manager permitted invoice flow and denied
  deletion, Tenant invoice/payment refresh, Owner deletion, and historical and
  replacement Tenant privacy checks passed using Staging Auth, the hosted
  HTTPS Backend and AppRouter on both iPhone Simulators.
- The replacement invoice and its details were verified to exist. The new
  Tenant could read them; the old Tenant was denied profile, contract, invoice
  and details reads by query and document ID while retaining their own history.
- Hosted Staging write freeze, backup/checksum, migration, Rules verification,
  API re-enable and a Hybrid operation passed. Pre-write rollback passed.
  Post-write rollback was refused with the ledger preserved; fix-forward is
  the recovery mode after Hybrid writes.
- Backend **33/33**, Flutter **165/165**, Rules **124/124**, analyze and diff
  check passed.

### Production cutover evidence

- Baseline ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`, was
  freshly read and backed up byte-for-byte to
  `docs/firebase/backups/rentflow-2026-bb41d819-6896-4341-a6c3-d435f5fdf8c8-20261229T042116Z.rules`.
- Data backup:
  `docs/firebase/backups/rentflow-2026-migration-data-20261229T042551Z.json`,
  mode `0600`, SHA-256
  `4c579f2dde058622aff2a09b9cc3e96c5d1000bc5214792c0d863fe1cf80e455`.
- Dry-run: **4/4 valid**. Migration created **4 summaries**. Post-migration
  audit: 4 summaries, 2 invoices, 2 payments, 0 locks, 10,998,851 VND
  invoiced, 10,998,851 VND paid and 0 outstanding.
- Live Ruleset API readback: `5698fbea-3690-44bc-9673-8af57077fa49`, SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Backend source manifest SHA-256:
  `e587b2e4083116065507e700e0cb0f5fd612bc50e022fe762555d9d239d9816a`.
  Vercel deployment `dpl_3tSxAaidpS5u6aZsGv4gBEqSaraS` is READY; readiness
  confirmed Production Firestore access and writes enabled.
- Production-configured local Simulator builds launched on both iPhones at the
  login screen. No Production business writes were made. Authenticated
  Production Owner/Tenant journeys and app-store distribution were not
  performed.

After any Hybrid write, do not restore old Rules or overwrite the backup.
Pause Backend writes, retain Hybrid Rules, audit invoice/payment ledger and
summaries, and fix forward. Old app binaries that still issue direct billing
writes are denied by Hybrid Rules and require a compatible client build.

Final status: **Hybrid Rules, summaries migration and Backend are deployed and
verified; Staging cross-role acceptance passed; authenticated Production UI
acceptance/client distribution remain operational follow-up.**
