# RentFlow Backend — Hybrid API

Local development and automated tests remain Emulator-only. The source now has
a separate hosted Production configuration that uses Firebase Admin SDK
Application Default Credentials and refuses all Emulator host variables. No
Production identity or hosting resource is configured here. See
[`docs/architecture/hybrid-production-cutover.md`](../docs/architecture/hybrid-production-cutover.md)
for the cutover checklist and remaining external requirements.

The Staging Backend is hosted at `https://rentflow-backend-staging.vercel.app`
using a Staging-project-scoped keyless workload identity. Staging HTTPS health
and synthetic role/API checks pass. Production remains **BLOCKED** pending
authenticated cross-device Staging UI acceptance, full cutover/rollback
rehearsal, a separate Production-scoped workload identity and a fresh
write-controlled data backup/audit. A non-secret
`gcloud projects describe rentflow-2026` check now succeeds. No Production
data was written, no migration was applied, and no Rules were deployed. The
exact current API surface is documented in
[`docs/api/hybrid-backend.md`](../docs/api/hybrid-backend.md).

## Identity terms in the current Firestore schema

- **Firebase UID**: the authenticated identity from the verified Firebase ID
  Token. It is the document ID of `AuthUidMappings/{uid}` and of active
  `ManagerAssignments/{uid}`.
- **Users document ID**: `AuthUidMappings/{uid}.user_document_id`, used to read
  `Users/{userDocumentId}`. It can differ from the Firebase UID.
- **User ID**: `AuthUidMappings/{uid}.user_id`, which must match
  `Users/{userDocumentId}.user_id`.
- **Owner ID**: Owner-owned Firestore data uses the Owner's Firebase UID in
  `owner_id`. For a Manager, Owner ID comes from the active Manager assignment.
- **Tenant ID**: the document ID of a business record in `Tenants`. It is
  distinct from both the Tenant's Firebase UID and Users document ID. One
  Tenant account can have linked profiles owned by multiple Owners.

## Request flow

```text
HTTP request
  -> authenticate middleware: verify Firebase ID Token with Admin SDK
  -> authorization middleware: resolve AuthUidMappings and Users
  -> auth.service: validate account, role and Manager assignment
  -> controller: return only the sanitized business profile
```

For a property-scoped future route, use the authorization middleware after
`loadBusinessUser`:

```js
router.post(
  "/properties/:propertyId/example",
  authenticate,
  authorization.loadBusinessUser,
  authorization.requirePermission("bills"),
  controller,
);
```

The route parameter selects the target resource; it does not prove access.
Owner ownership is checked against `Properties/{propertyId}.owner_id`. For a
Manager, the backend checks an active `ManagerAssignments/{firebaseUid}`
record, its `property_ids`, its `permissions`, its `properties/{propertyId}`
assignment document, and the property's real Owner. `role`, `ownerId`, and
`userId` from request body/query/header are never used to authorize.

`GET /api/auth/me` returns the authenticated UID, mapped user IDs, role,
display name, resolved Owner ID, linked Tenant profile IDs/Owner IDs, or
Manager property IDs and permissions. It omits phone number, raw Firestore
documents, invitation codes, and credentials.

## Start and test

Start the existing Auth and Firestore emulators first. In another terminal:

```sh
cd backend
FIREBASE_PROJECT_ID=demo-rentflow \
FIRESTORE_EMULATOR_HOST=127.0.0.1:8099 \
FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9199 \
npm test
```

The integration tests create short-lived test users and documents in the
emulators and clean them up afterward. They fail closed if the project or
emulator hosts are missing.

To start the API:

```sh
cd backend
cp .env.example .env
npm start
```

`GET /api/health/live` checks process liveness. `GET /api/health/ready` makes
a minimal Firestore read; it reports dependency status without returning any
document contents. `/api/health` and `/api/health/firebase` remain aliases.

The API applies a 32 KiB JSON request limit, service-level input validation,
finite Node HTTP timeouts, request IDs and redacted structured request logs.
It applies an in-memory 120-request-per-minute IP limit by default. This
storage is suitable only for the first single-instance deployment; do not add
replicas without moving the limiter to a shared host facility. Behind a single
trusted HTTPS proxy, set `TRUST_PROXY_HOPS=1`; otherwise leave it at `0`.

## Hosted runtime configuration (not deployed)

The Production process requires `NODE_ENV=production` and an explicit
`FIREBASE_PROJECT_ID` other than `demo-rentflow`. It refuses either Firebase
Emulator host variable, a `GOOGLE_APPLICATION_CREDENTIALS` key file, and a
mismatched `GCLOUD_PROJECT`. Firebase Admin uses ADC, so the host must attach a
dedicated workload identity. Do not copy a developer ADC file or service-account
key into a hosting secret.

Use host-provided `PORT` and bind to the host interface. With one trusted
reverse proxy, a paused initial configuration is:

```text
NODE_ENV=production
FIREBASE_PROJECT_ID=<approved project id>
HOST=0.0.0.0
PORT=<provided by host>
TRUST_PROXY_HOPS=1
API_RATE_LIMIT_PER_MINUTE=120
API_WRITES_ENABLED=false
```

The API write pause is an operational cutover control, not an authorization
boundary. Firestore Rules must independently deny API-owned client writes.
When writes are paused, API reads and health checks continue while API
mutations return HTTP 503 `WRITES_PAUSED`. At the verified 2026-12-29 cutover, Production writes were enabled after Rules
and ContractBillingSummaries migration passed their gates. The deployed
readiness endpoint is the operational source of truth. For a new deployment,
keep writes paused until its Rules, summary migration and client rollout have
been verified together. Emulator development defaults to writes enabled.

## Try `/api/auth/me` with curl

First create/sign in to a **demo account in Auth Emulator**. Keep the token in
your shell variable; do not paste or publish it:

```sh
TOKEN="$(curl -sS \
  'http://127.0.0.1:9199/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key' \
  -H 'content-type: application/json' \
  --data '{"email":"demo-termination-owner@example.invalid","password":"Demo-only-RentFlow-42!","returnSecureToken":true}' \
  | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>process.stdout.write(JSON.parse(s).idToken))')"
```

Then call the API:

```sh
curl -i 'http://127.0.0.1:3000/api/auth/me' \
  -H "Authorization: Bearer $TOKEN"
unset TOKEN
```

Expected: HTTP 200 and a sanitized Owner profile. For a Manager or Tenant,
sign in with that Emulator account instead. An existing demo account must have
its matching `AuthUidMappings` and `Users` records seeded in the Emulator.

To verify rejection with no token:

```sh
curl -i 'http://127.0.0.1:3000/api/auth/me'
```

Expected: HTTP 401 with `AUTH_TOKEN_REQUIRED`. A valid Firebase token that has
no matching RentFlow profile receives HTTP 403; a suspended account or
inactive Manager assignment is also denied.

## Contract termination API (Emulator only)

Two Owner-only endpoints now use the same authentication and resolved business
profile as `/api/auth/me`:

| Method and path | Purpose |
| --- | --- |
| `GET /api/contracts/:id/termination-preview` | Reads the contract, room lock, linked Tenant, billing summary, issued invoices and payment transactions, then returns blockers and safe invoice totals. |
| `GET /api/contracts/properties/:propertyId/active-room-rents` | Returns verified active contract rents for occupied rooms in one property. Owner ownership or Manager assignment with `contracts` permission is checked by the API; Flutter does not read `Contracts` or `ContractRoomLocks` directly. |
| `POST /api/contracts/:id/terminate` | Rechecks those records in a Firestore transaction, then ends the contract, releases its room and lock, records the deposit settlement, and creates the linked Tenant notification atomically. |
| `PATCH /api/contracts/:id/terms` | Owner-only update of monthly rent, end date and note. Uses an expected-current snapshot to reject stale edits, validates the active contract and its Owner/property/room/Tenant/lock links in a transaction, and writes a private `ContractTermsAudits` record. Previously issued invoice snapshots are never changed. |

The server gets the Owner ID from the resolved Firebase UID and the contract
document. It ignores identity, role, paid totals and status claims from the
request body. The POST accepts only `moveOutDate`, `reason`, `note`,
`depositReceivedAmount`, `depositDeductionAmount`, `depositDeductionReason`,
`depositRefundConfirmed`, `settlementNote`, `finalInvoiceDecision` and
`finalInvoiceId`. It never marks an invoice paid. An optional final invoice
must already be a fully paid `FINAL_SETTLEMENT` invoice for that contract.
The Tenant business profile is required; a Tenant RentFlow account is not. A
termination notification is created only when that profile has a verified
linked Tenant account.

Run the endpoints with the emulator setup above and a Firebase Auth Emulator
ID token. Keep the token in a local shell variable and do not paste it into
chat, source control or logs:

```sh
curl -i 'http://127.0.0.1:3000/api/contracts/CONTRACT_ID/termination-preview' \
  -H "Authorization: Bearer $TOKEN"

curl -i -X POST \
  'http://127.0.0.1:3000/api/contracts/CONTRACT_ID/terminate' \
  -H "Authorization: Bearer $TOKEN" \
  -H 'content-type: application/json' \
  --data '{"moveOutDate":"2026-12-25","reason":"Hai bên thống nhất kết thúc thuê","note":"","depositReceivedAmount":500000,"depositDeductionAmount":0,"depositDeductionReason":"","depositRefundConfirmed":true,"settlementNote":"Đã hoàn tiền","finalInvoiceDecision":"NO_ADDITIONAL_INVOICE","finalInvoiceId":null}'
```

The integration test exercises these endpoints through the real Flutter
AppRouter and the Owner's Firebase Auth Emulator token. The Hybrid Rules file
`firestore.hybrid.contract-termination.proposed.rules` denies direct client
contract updates/termination while retaining Rules-validated contract creation.
This is an Emulator candidate, not a Production deployment.

The source supports local Emulator mode and separate hosted Staging and
Production deployments using project-scoped Workload Identity Federation.
The Hybrid Rules executable was measured at 219,741 bytes through an isolated
Rules API probe. The Production cutover later deployed that verified candidate
and migrated ContractBillingSummaries; see
[`docs/architecture/hybrid-production-cutover.md`](../docs/architecture/hybrid-production-cutover.md)
for the active Ruleset and migration audit. Client SDK billing writes are
denied by Hybrid Rules. Production Flutter defaults enable the Hybrid API and
summary-backed billing, while Staging and Emulator defaults stay isolated.
API errors fail closed and never fall back to Firestore writes.

## Hybrid billing and lifecycle APIs

See [`docs/api/hybrid-backend.md`](../docs/api/hybrid-backend.md) for the
complete route, identity, permission and rollout summary.

| Method and path | Who may call | What it does |
| --- | --- | --- |
| `POST /api/billing/invoices` | Active Owner; active Manager with `bills` for the requested assigned property | Validates the invoice snapshot and source records, then atomically creates the issued invoice, details, billing summary and Owner/Tenant notifications. |
| `POST /api/billing/invoices/:invoiceId/payments/cash` | Active Owner only | Atomically creates a separate CASH transaction and updates paid balance/status/summary. Supports stable idempotent retry. |
| `DELETE /api/billing/invoices/:invoiceId` | Active Owner only | Deletes an unpaid invoice and its detail snapshots, records an audit snapshot and decrements the summary in one transaction. |
| `DELETE /api/lifecycle/properties/:propertyId` | Active owning Owner only | Hard delete only when dependency-free; otherwise archive as `INACTIVE`; blocks active contracts, unpaid invoices and Manager assignment. |
| `DELETE /api/lifecycle/rooms/:roomId` | Active owning Owner only | Hard delete unused room and empty lock; archives room with historical references; blocks active contract/unpaid invoice. |
| `POST /api/lifecycle/rooms/:roomId/archive` | Active owning Owner only | Explicit archive after rechecking dependencies in transaction. |
| `DELETE /api/lifecycle/tenants/:tenantId` | Active owning Owner only | Hard delete only an unused profile; otherwise archive it and preserve linked account/history. |
| `DELETE /api/lifecycle/services/:serviceId` | Active owning Owner only | Delete unused service or pause it and end open applications when history exists. |
| `DELETE /api/lifecycle/properties/:propertyId/utility-rates/:rateId` | Active owning Owner only | Delete an unused rate/restore prior lock, or end a rate referenced by readings/invoices. |
| `DELETE /api/lifecycle/properties/:propertyId/utility-readings/:readingId` | Owner; or active assigned Manager with `utilityReadings` | Delete only an unreferenced reading; validates invoice, adjustment, chain and lock state transactionally. |
| `DELETE /api/lifecycle/notifications/:notificationId` | Active recipient Owner, Manager or Tenant | Delete own notification; Manager derived events are hidden with a scoped read marker. |
| `POST /api/lifecycle/maintenance/:requestId/cancel` | Active linked Tenant account only | Cancels only its own pending request; keeps the request history, writes `DataLifecycleAudits`, and refreshes the Owner notice atomically. |

The issuance transaction checks the Owner/Manager identity and property scope,
active contract, room and Tenant business profile, duplicate period, invoice type,
source readings/rates/service applications, rent calculation, each detail
amount, invoice total, final-settlement restrictions and the billing summary.
It validates the Owner mapping and, only when the Tenant profile is linked,
the Tenant user and `AuthUidMappings` relationship before writing that
Tenant's notice. An unlinked profile is billable using its required `tenant_id`;
the account ID is stored as null and no Tenant notification is created. A
Manager's assignment and `bills` permission are re-read in
the transaction so a concurrently revoked permission cannot authorize an
issuance. The invoice request has an idempotency fingerprint; a repeated
identical request returns the already-issued record, while a conflicting reuse
is rejected. Firestore transactions serialize competing issuances, cash
payments and deletions against the same invoice/summary records.

When a Tenant links an account later, the app queries invoices and payment
records through each linked business profile and Owner. It includes account
metadata matching the signed-in User document or null, so invoices issued
before the link appear in that Tenant's history. Direct invoice reads still
re-check the profile, contract, room, Owner and linked account in Firestore
Rules. The Backend derives `tenant_user_id` from the profile and ignores any
value sent by Flutter.

For regular and final-settlement invoices, `tenant_id` must identify the
Tenant profile referenced by the active contract. `tenant_user_id` is optional
and server-derived: an unlinked or pending profile can be invoiced with a null
account ID. Tenant notices are only created after the profile, active Tenant
Users record and Auth UID mapping agree. When the Tenant links later, the
historical profile-scoped invoice query includes documents with a null account
ID; direct reads still enforce the linked profile and contract relationship.

On 2026-12-29 this fix was deployed to Staging (`dpl_7fNBKvvc5cjXahZ58fXpQngr1gy9`)
and then Production (`dpl_GU8V7VmCprPzGWFBLCAUuDFaSBav`). The Staging Owner
AppRouter check and local Emulator issuance/payment/termination tests passed.
Production was checked read-only through readiness; no Production business
transaction was performed.

For Flutter Emulator integration, start Backend with
`FIREBASE_PROJECT_ID=demo-rentflow`, Auth Emulator at `127.0.0.1:9199` and
Firestore Emulator at `127.0.0.1:8099`, set `API_WRITES_ENABLED=true`, then build with:

```sh
--dart-define=HYBRID_BILLING_API=true \
--dart-define=API_BASE_URL=http://127.0.0.1:3000
```

The alternate hybrid candidate Emulator config uses ports 9299/8299, so pass
those ports through its matching Firebase Dart defines and Backend environment.
Do not point the Emulator configuration at Production.

## Hosted staging and keyless Firebase Admin

The Vercel entry point is the Express application exported by `src/app.js`.
`src/local-server.js` remains the local HTTP process entry point used by
`npm start` and `npm run dev`. Vercel's current Node.js 26 runtime matches the
`engines.node` range. The app uses Vercel OIDC and Google Workload Identity
Federation through `src/config/vercel-wif-credential.js`; there is no service
account key file or credential value in source control.

Staging and Production use separate Vercel projects and Google workload
identity pools/service accounts. Each GCP provider condition is restricted to
its matching Vercel project and `production` deployment environment. Both
service accounts use `roles/datastore.user`; no service-account key is stored.
The latest Production backend deployment is `dpl_FqenD6ceDLRwvGfj3rVnxtzfGMf5`
at `https://rentflow-backend-production.vercel.app`. Its post-deployment
readiness response confirmed `environment: production`, Firestore ready, and
`writesEnabled: true`. The deploy used the locally tested runtime/config source
manifest SHA-256 `aa1b5d8cbfe8125e6d9c1974ebf543fe1cb4f08ff34874f75b9e564e481535e8`.
`backend/.vercelignore` excludes `.env*`, tests, generated files and local
dependencies from the upload.
Lifecycle API requests still validate Firebase ID tokens, current roles,
resource ownership and dependencies transactionally. Keep `.env` local and Emulator-only. Hosted
environments receive only the non-secret WIF identifiers (`GCP_PROJECT_NUMBER`,
`GCP_SERVICE_ACCOUNT_EMAIL`, `GCP_WORKLOAD_IDENTITY_POOL_ID`,
`GCP_WORKLOAD_IDENTITY_POOL_PROVIDER_ID`, and optionally `GCP_AUDIENCE`). Do
not put service-account keys or ID tokens in Vercel variables.

The isolated Firebase Staging project is `rentflow-staging-2026`, in
`asia-southeast1`, on Firestore Native Standard free tier. Its Firebase Rules
match the Hybrid candidate SHA `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
Synthetic demo fixtures are provisioned only by
`scripts/seed_contract_termination_staging.js`; the generated staging-only
password is held in macOS Keychain, not in this repository. The migration tool
accepts Staging only with its separate exact-project opt-in and has been
rehearsed with apply, verify and rollback on these synthetic records.

Lifecycle routes are deployed to Staging as `dpl_8r5VzTUqTMdaL9AWzT3P9RbMziyp`
and to Production as `dpl_78Axdj4iDpv7gw6RvUcZnvA8wKwf`. Owner, Manager and
Tenant lifecycle acceptance passed on Staging through AppRouter and the real
HTTPS API, with isolated Staging fixtures. Every route
rechecks current identity, ownership and dependent records in the Backend;
write operations preserve business history and create `DataLifecycleAudits`.
The property transaction checks Owner-scoped Manager/Invitation records and
their exact nested property document rather than relying on a collection-group
index, which was absent in Staging.
Manager invitation/assignment status and Tenant-link invitation cancellation
remain on the existing Rules-guarded Owner flows. Contract deletion remains
unavailable because contracts become active immediately and must be retained;
termination is the supported contract lifecycle operation. Production Rules
release `340dbb1e-3018-4c96-a32d-30c5d80a9951` is verified against candidate
SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.

## payOS online payments — implementation and configuration gate

The source now contains Owner channel setup, Tenant checkout/status, verified
webhook reconciliation, and atomic Firestore payment application. Production
uses the official `@payos/node` provider only; synthetic providers are injected
by tests and there is no production runtime mock-provider switch.

Before an Owner can connect a channel, the hosted Backend requires these
server-only settings from its secret manager:

```text
PAYOS_CREDENTIAL_ACTIVE_KEY_ID=<key id, 1-32 letters/digits/_/->
PAYOS_CREDENTIAL_KEYRING_JSON=<JSON map of key ids to canonical base64 32-byte AES keys>
PAYOS_WEBHOOK_BASE_URL=https://<backend-host>
PAYOS_RETURN_URL=https://<backend-host>/api/payments/return
PAYOS_CANCEL_URL=https://<backend-host>/api/payments/cancel
```

Never place those values in Flutter, Firestore, source control, or chat. Each
Owner enters their own Client ID, API Key and Checksum Key through the existing
app screen. Before confirmation, the Backend stores an AES-256-GCM encrypted
pending credential envelope and marks a new channel `VERIFYING`. This lets
payOS's signed webhook validation probe be checked before the channel is
promoted to `CONNECTED`. Probe events only mark pending verification; they
never create a payment transaction, update an invoice or notify a Tenant. The
Backend returns only redacted status and bank-account display fields. Retain
old key IDs until all credentials encrypted under them have been rotated or
re-encrypted.

The webhook URL registered for an Owner is
`<PAYOS_WEBHOOK_BASE_URL>/api/payments/payos/webhooks/<owner-firebase-uid>`.
`PAYOS_WEBHOOK_BASE_URL` must be the bare HTTPS origin with no path, query or
fragment. The return and cancel URLs above are static Backend pages; neither
page trusts payOS redirect query parameters as settlement evidence.
Connecting a channel calls payOS `confirm-webhook`, which validates and adds
or updates that channel's webhook URL. It can replace a callback used by
another integration on the same channel. The Owner screen now requires an
explicit confirmation after warning about this side effect. Use a channel
dedicated to RentFlow, or confirm that replacing its webhook is intended.
The Backend verifies the signature and fetches the authoritative payment
request from payOS before changing the ledger. Firestore transactions update
the invoice, payment transactions, summary, notifications, order and invoice
lock together. Amount inconsistencies are preserved as unallocated payments
for reconciliation; they are never treated as settled, and the system never
issues an automatic refund.

Synthetic-provider acceptance runs through authenticated HTTP routes against
Firebase Auth and Firestore Emulators. It verifies real Firestore transaction
behavior, but does not verify live payOS channel credentials, external webhook
delivery, or bank settlement. The provider has not been called for a real
payment in this implementation pass.

The implementation was deployed to the separate Vercel Staging project as
`dpl_CsR66VCV3AzxWhhuCAdksbSiU2AP`. Its readiness check returned Staging with
Firestore ready and writes enabled. The authenticated payOS Owner route is
present (unauthenticated requests receive `401 AUTH_TOKEN_REQUIRED`). Staging
channel setup and checkout have not been run because no Owner channel was
configured and creating a provider payment link is prohibited until explicitly
approved. Production was not deployed or changed.

Staging encryption and callback settings were added only to the Staging
Vercel project, after confirming there were zero existing
`OwnerPayOSChannels` documents. A fresh cryptographically random 32-byte AES
key was generated directly in memory and stored only as a Vercel Secret; its
value was never printed or written to the workspace. The follow-up Staging
deployment is `dpl_8RpxCBQjacDigjf5T9MmLC4avwnP`. `/api/health/payos` reports
all four configuration checks true (keyring, webhook, return, cancel) without
returning the key. The Owner and Tenant Staging sessions reached their real
AppRouter UI and authenticated against the hosted Staging API. The Owner setup
page rendered its disconnected state and credential fields. The Owner later
attempted connection; Vercel request logs showed two `PUT` responses with
HTTP 502 and matching webhook probe `POST` requests with HTTP 404. The prior
service stored credentials only after `confirm()` returned, so the probe had
no Owner channel/checksum key and the SDK rejected webhook validation. The
previous code swallowed the SDK error; its underlying payOS provider code is
not recoverable from retained logs. The Vercel requests prove the webhook
probe was rejected, and the source maps that path to
`PAYOS_WEBHOOK_ORDER_NOT_FOUND`; there is no evidence that the Owner's entered
credentials were invalid. The fix is deployed as
`dpl_Fe5HrWJ5REQNz4y3wYEH4eX223JN`: pending credentials are encrypted and
available only to signature verification during the probe, then promoted only
after a signed probe succeeds. Emulator tests pass 78/78, and the Owner
AppRouter acceptance passed after deployment. The channel remains disconnected;
the prior failed attempt did not persist credentials. No successful webhook
registration, payment link or transaction has been observed.


## Final payOS Production status (2026-12-30)

The current Production Backend is Vercel deployment
`dpl_BGLUG1YykKmeDtS5H55YTEKhRurV` (ready), deployed from source manifest
SHA-256 `04cc964342ae0e7103ec1869e77ad10fc6851e4d2dbd84626b4fc9db4a774719`.
Production `/api/health/ready` reports Firestore ready and writes enabled;
`/api/health/payos` reports keyring, webhook, return and cancel configuration
checks true without disclosing key material. Production uses the existing
project-scoped WIF configuration and Firebase project `rentflow-2026`. No
No Production Owner channel is connected and no Production payment link or
transaction was created. The user will connect the Owner's channel directly
from the app; first confirm that setting its webhook should not replace a
callback used elsewhere.

Final Emulator regression on a fresh Auth/Firestore Emulator loaded from the
exact candidate `firestore.hybrid.contract-termination.proposed.rules` passed
Rules 131/131 and Backend 79/79. Flutter full suite passed 193/193. The
real 10,000 VND Staging order `492243288` was already verified by payOS and the
Staging AppRouter acceptance passed for Owner and Tenant. These checks do not
constitute a Production payment test. Production Firestore Rules were not
changed: live Ruleset `340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256
`faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`. See
`docs/production/payos-production-operations.md` and
`docs/security/payos-api-security-audit-2026-12-30.md`. Owner channel and
checkout-cancel endpoints now have persistent per-owner Firestore limits; the
generic IP limiter is still per Vercel instance.

The exact candidate Rules diff only binds Tenant invitations to an active
contract. A read-only Production inventory found one pending legacy invitation
without `contract_id`; the tested candidate was held to avoid stranding it.
No invitation was edited and no Rules were deployed.
