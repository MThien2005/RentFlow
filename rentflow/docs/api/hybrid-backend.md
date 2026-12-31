# RentFlow Hybrid Backend API

The Backend has separate hosted Staging and Production deployments. Staging is
live at `https://rentflow-backend-staging.vercel.app` and targets only
`rentflow-staging-2026`. Production is live at
`https://rentflow-backend-production.vercel.app`; readiness reports Firestore
ready and writes enabled. Production Flutter defaults to the Production Firebase
project and Hybrid billing API. Staging and Emulator do not inherit the
Production API URL; set their Staging flags explicitly.

## Base routes

| Method | Path | Access | Purpose |
| --- | --- | --- | --- |
| `GET` | `/api/health/live` | Public | Process liveness only. |
| `GET` | `/api/health/ready` | Public | Readiness plus a minimal Firestore dependency check. |
| `GET` | `/api/auth/me` | Verified Firebase user | Sanitized business identity and scoped role information. |
| `GET` | `/api/contracts/:id/termination-preview` | Owner of the contract | Read-only invoice/deposit/contract preview for termination. |
| `POST` | `/api/contracts/:id/terminate` | Owner of the contract | Atomic contract termination, room release, history and Tenant notice. |
| `PATCH` | `/api/contracts/:id/terms` | Owner of the contract | Update active contract monthly rent, end date and note with stale-write detection and an audit snapshot. Issued invoices are unchanged. |
| `POST` | `/api/billing/invoices` | Owner; or assigned active Manager with `bills` permission | Validate and issue regular/final invoice, details, summary and notices atomically. |
| `POST` | `/api/billing/invoices/:invoiceId/payments/cash` | Owner | Record an idempotent cash transaction and update invoice/summary/notices atomically. |
| `DELETE` | `/api/billing/invoices/:invoiceId` | Owner | Delete an eligible unpaid invoice, its details and notices, audit it, and update summary atomically. |
| `DELETE` | `/api/lifecycle/properties/:propertyId` | Owning Owner | Hard delete only if dependency-free; otherwise archive as `INACTIVE`; blocks active contract, unpaid invoice and Manager assignment. |
| `DELETE` | `/api/lifecycle/rooms/:roomId` | Owning Owner | Hard delete unused room and empty lock; archive room with history; blocks active contract/unpaid invoice. |
| `POST` | `/api/lifecycle/rooms/:roomId/archive` | Owning Owner | Explicit room archive with transactional dependency checks. |
| `DELETE` | `/api/lifecycle/tenants/:tenantId` | Owning Owner | Hard delete an unused, unlinked profile; archive linked or historically referenced profiles; blocks active contract, unresolved invoice, open maintenance and pending link invitation. |
| `DELETE` | `/api/lifecycle/services/:serviceId` | Owning Owner | Hard delete unused service; pause service and end open applications when invoice/application history exists. |
| `DELETE` | `/api/lifecycle/properties/:propertyId/utility-rates/:rateId` | Owning Owner | Delete an unused rate and restore the previous rate lock, or end a rate referenced by readings/invoices. |
| `DELETE` | `/api/lifecycle/properties/:propertyId/utility-readings/:readingId` | Owner; or assigned Manager with `utilityReadings` | Delete only an unreferenced reading; protects invoice snapshots, adjustments, later readings and meter lock in a transaction. |
| `DELETE` | `/api/lifecycle/notifications/:notificationId` | Owning recipient | Delete a personal notification; Manager synthetic events use a scoped hidden marker rather than deleting the source event. |
| `POST` | `/api/lifecycle/maintenance/:requestId/cancel` | Linked Tenant profile owner | Cancels a `PENDING` request atomically, preserves its document, writes a lifecycle audit and updates the Owner notification. Repeated cancellation is idempotent; processing/completed requests return conflict. |

Manager assignment changes continue through the existing Owner assignment flow and Rules: suspension is reversible, revocation is terminal for the invitation/assignment, and revocation removes effective access without deleting the Manager or historical records. Tenant-link invitation cancellation continues through its existing Owner transaction. There is no contract deletion endpoint: created contracts become active immediately, and active/ended contract history must be retained; termination is the supported lifecycle operation.

The lifecycle routes are deployed to Staging in Vercel deployment
`dpl_8r5VzTUqTMdaL9AWzT3P9RbMziyp` and Production in deployment
`dpl_78Axdj4iDpv7gw6RvUcZnvA8wKwf`. Owner AppRouter acceptance exercised the
HTTPS property deletion endpoint against a disposable empty Staging property.
The Backend checks Owner-scoped Manager and invitation roots and reads exact
nested membership documents transactionally, avoiding a collection-group
index dependency. Production readiness was verified after deploy; no
Production business request was issued.

Authenticated routes require `Authorization: Bearer <Firebase ID token>`. The
Backend resolves Firebase UID through `AuthUidMappings` and `Users`; it does
not trust role, Owner ID, Tenant ID or Manager scope supplied by a client.
Manager assignment, status, permission and property scope are rechecked on the
server. Firestore Rules deny direct Client SDK writes for API-owned billing
and termination operations; API errors never fall back to direct writes.

## Emulator example

Obtain a token only from the Auth Emulator using a demo account. Keep it in a
private shell variable; never paste it into logs or reports.

```sh
curl -i http://127.0.0.1:3000/api/health/ready

curl -i http://127.0.0.1:3000/api/auth/me \
  -H "Authorization: Bearer $TOKEN"
```

The local Hybrid configuration uses Backend port `3000`, Auth Emulator port
`9299`, and Firestore Emulator port `8299`. It targets `demo-rentflow`; never
use these local flags to indicate that an app is connected to Production.

## Production gate

Production requires a dedicated host workload identity using ADC, an HTTPS
endpoint, a separately isolated hosted staging project and rehearsal,
verified live Rules backup, a no-write migration dry-run, data backup and
rollback plan. Do not set `API_WRITES_ENABLED=true` before the verified Rules,
summary migration and compatible Flutter rollout are ready together.

Current Staging status (2026-12-28): hosted HTTPS readiness is **PASS** at
`https://rentflow-backend-staging.vercel.app/api/health/ready`; it reports
Staging and a ready Firestore dependency. Staging uses a project-scoped,
keyless Vercel OIDC → Google Workload Identity binding. The non-secret
`gcloud projects describe rentflow-2026` check now succeeds. Production is
Tenant live UI acceptance now passes on iPhone 17: linked historical invoices,
paid status, and termination notifications are visible; direct/query reads for
the replacement Tenant's contract and profile are denied. Historical invoice
compatibility was fixed for `issued_at`/`InvoiceDetails.name` and embedded
snapshots. Production is still **BLOCKED**: new invoice issuance plus
invoice-deletion/Manager UI cases and the exact Staging freeze, backup,
migration, Rules, API-enable and post-write rollback rehearsal are incomplete.
No Production data, Rules or feature flags changed.

The Staging Backend now validates and can delete a legacy unpaid invoice that
lacks `detail_ids`/`detail_count` only if its complete normalized detail ledger
matches the invoice relationships and total. The change is covered by Backend
Emulator tests and is deployed only to the Staging Vercel project. See the
dated acceptance entry in the cutover guide for the Staging UI and Admin audit.
See [`hybrid-production-cutover.md`](../architecture/hybrid-production-cutover.md)
for the exact safety sequence and current blocker.

## Staging write-freeze rehearsal — 2026-12-28

Staging was paused and resumed using the same Vercel project, without changing
the API contract. While paused, a POST returned `503 WRITES_PAUSED`; after the
rehearsal Staging readiness returned `writesEnabled: true`. Production remains
separate and paused. Do not treat the Staging rehearsal as Production approval:
the old-Tenant authenticated privacy check against the new invoice and
Production source parity remain open.

## Cutover verification — 2026-12-29

The dated sections above describe earlier checkpoints and are superseded by
this verified cutover:

- Staging demo login is automated by the local-only `.env.staging.test` and
  `scripts/run_staging_integration_test.js`. The file is ignored and mode
  `0600`; its values are never printed or embedded in application source/builds.
- Staging Owner, Manager, historical Tenant and replacement Tenant UI/API
  acceptance passed. Replacement Tenant invoice visibility and old Tenant
  query/document-ID denial were verified after confirming invoice details
  existed. Backend tests **33/33**, Flutter **165/165**, Rules **124/124**,
  analyze and diff check passed.
- Production active Ruleset: `5698fbea-3690-44bc-9673-8af57077fa49`, SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Latest Production Backend deployment `dpl_FqenD6ceDLRwvGfj3rVnxtzfGMf5` is
  READY. Post-deploy readiness reports Production, Firestore ready, writes
  enabled. Source manifest SHA-256:
  `aa1b5d8cbfe8125e6d9c1974ebf543fe1cb4f08ff34874f75b9e564e481535e8`.
- Firestore Rules release `340dbb1e-3018-4c96-a32d-30c5d80a9951` is active in
  `rentflow-2026`; its Rules source SHA-256 is
  `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
  Exact-byte pre-deploy source backup and rollback configuration are listed in
  the Data Deletion Lifecycle checkpoint.
- ContractBillingSummaries dry-run: **4/4 valid**; applied and verified **4
  summaries**. Final audit: 2 invoices, 2 payments, 0 unpaid/outstanding,
  totals 10,998,851 VND invoiced and paid, 0 locks.
- Production-configured local Simulator builds launched on iPhone 17 Pro and
  iPhone 17 at login. This is not a signed-in Production business-flow test;
  no Production test data or transactions were created.

For recovery, pre-write rollback requires the coordinated freeze and backups.
After a Hybrid write, keep Hybrid Rules and fix forward after pausing Backend
writes; do not restore legacy direct-write Rules or overwrite the backup.
Existing old clients need a compatible distributed build because their direct
billing writes are denied by Hybrid Rules.

## Tenant identity hotfix — 2026-12-29

`tenant_id` is the required Firestore Tenant-profile document ID. `tenant_user_id`
is optional and is never accepted as an authority from a billing request. The
Backend reads the profile referenced by the contract, then derives a linked
Users document ID only when the profile is `LINKED` and the Users record,
Firebase UID mapping, role and active state agree. An unlinked/pending profile
with no account ID remains billable. In that case invoices, details and payment
records store `tenant_user_id: null`; Owner notices are still written, while
Tenant notices are omitted. Payments and termination use the business profile
and do not require a Tenant login.

When that profile links later, Tenant history is loaded per linked Tenant
profile and Owner, including historical invoice/payment documents whose
`tenant_user_id` is null. A direct document read still checks the linked
profile, contract, Owner and account relationship. Tenant Flutter list queries
are split into the linked-user and null-account cases because Firestore's Dart
`in` filter cannot contain null.

The rent calculator uses inclusive calendar dates. A short final-period range
such as 24–29 December is suggested as `ACTUAL_DAYS` (six charged days); Owner
may explicitly select `FULL_MONTH`. The Backend revalidates the submitted rent
snapshot against the contract rent and settlement cutoff before its atomic
invoice/details/summary/notice transaction.

The tested Backend source manifest SHA-256 for this hotfix is
`1f54bcaf8ae651c7be0e881dbd75c16e913e52eb9e769a73d0924cac24e6a959`. Vercel
Staging deployment `dpl_7fNBKvvc5cjXahZ58fXpQngr1gy9` and Production deployment
`dpl_GU8V7VmCprPzGWFBLCAUuDFaSBav` both reached READY. Production's read-only
`/api/health/ready` returned `environment: production`, Firestore ready and
writes enabled. No Production invoice/payment/termination mutation was run.

## payOS online payment API — local implementation

These routes are registered under `/api/payments` in `src/app.js`. They use
the shared Firebase ID token authentication and resolved business profile.
Production uses only the official payOS SDK; test providers are injected by
tests, not selected through a production environment flag.

| Method | Path | Role | Behavior |
| --- | --- | --- | --- |
| `GET` | `/api/health/payos` | Public health | Returns only booleans for keyring and callback URL configuration; never returns key material. |
| `GET` | `/api/payments/return` | Public browser redirect | Static information page; does not confirm payment. |
| `GET` | `/api/payments/cancel` | Public browser redirect | Static information page; does not confirm cancellation/payment state. |
| `GET` | `/api/payments/owner-channel` | Owner | Returns connected/enabled and verified bank display details; never returns credentials. |
| `PUT` | `/api/payments/owner-channel` | Owner | Temporarily stores encrypted pending credentials, verifies payOS's signed webhook probe, then promotes the channel to connected. |
| `PATCH` | `/api/payments/owner-channel` | Owner | Enables or disables online checkout for the Owner channel. |
| `DELETE` | `/api/payments/owner-channel` | Owner | Disconnects the channel; existing payment orders retain encrypted credential snapshots for reconciliation. |
| `POST` | `/api/payments/invoices/:invoiceId/checkout` | Tenant | Derives tenant and amount from the authenticated account and invoice, reserves one idempotent payment order, then returns payOS checkout URL and QR data. |
| `GET` | `/api/payments/invoices/:invoiceId/status` | Tenant | Fetches provider state and reconciles transactions with Firestore. |
| `POST` | `/api/payments/invoices/:invoiceId/cancel-checkout` | Owning Owner | Cancels at payOS and verifies terminal state before releasing the invoice lock. |
| `POST` | `/api/payments/payos/webhooks/:ownerId` | payOS | Verifies HMAC and fetches authoritative provider state before atomic reconciliation. |

Owner channel request body:

```json
{"clientId":"<entered in Owner app>","apiKey":"<entered in Owner app>","checksumKey":"<entered in Owner app>"}
```

Checkout and status requests do not accept client-supplied owner, tenant,
amount, currency or invoice status as authority. The Backend reads these from
the authenticated Tenant profile and invoice. Pending provider links block
cash payments and invoice deletion until canceled/terminal state is confirmed.
Provider transaction IDs are deduplicated in a Firestore transaction. If
provider totals do not match the invoice, payment evidence is retained as
unallocated and an Owner reconciliation notice is created without marking the
invoice paid.

`PUT /api/payments/owner-channel` calls payOS `confirm-webhook`. That API
validates and adds or updates the webhook URL of the payment channel, so it
can replace a callback used by another integration on that channel. The Owner
screen now requires explicit confirmation after displaying this warning.
Connect only a channel dedicated to RentFlow or one whose webhook is intended
to be switched. The signed validation probe is accepted only while an Owner
channel has a pending verification attempt. It only marks that attempt; it
does not create a payment transaction, change an invoice or notify a Tenant.
Signed unknown orders outside this verification window remain rejected.

The source-level synthetic-provider acceptance exercises these routes through
Firebase Auth Emulator tokens and Firestore Emulator transactions. It covers
Owner channel access, Tenant scoping, role denial, repeated checkout, persistent
rate limiting, ambiguous create timeout, webhook signature rejection, replay,
provider amount mismatch, Owner cancellation, and cash-payment exclusion while
a checkout is active. This does not prove external payOS delivery or bank
settlement. A real Owner channel must be configured through the app after the
hosting keyring/HTTPS callback settings exist; do not send credentials through
chat or logs.

For Staging, the three configured HTTPS URLs use the exact routes
`https://rentflow-backend-staging.vercel.app/api/payments/payos/webhooks/<owner-firebase-uid>`,
`https://rentflow-backend-staging.vercel.app/api/payments/return`, and
`https://rentflow-backend-staging.vercel.app/api/payments/cancel`. The health
endpoint reports configuration booleans only.

The payOS source was deployed to the separate Vercel Staging project as
`dpl_CsR66VCV3AzxWhhuCAdksbSiU2AP`. `/api/health/ready` returned HTTP 200 with
`environment: staging` and Firestore ready; an unauthenticated GET to
`/api/payments/owner-channel` reached the route and returned HTTP 401. No
authenticated channel or checkout request was issued against Staging because
there is no configured Owner payOS channel. Production was not deployed.

The follow-up Staging deployment is `dpl_8RpxCBQjacDigjf5T9MmLC4avwnP`.
Read-only checks returned readiness HTTP 200 (`environment: staging`,
Firestore ready), payOS config health HTTP 200 with all four booleans true,
return/cancel pages HTTP 200, and an invalid unsigned webhook HTTP 400. No
secret value was emitted and no payment order was created.

The Owner's two failed channel attempts were observed in Vercel logs on the
prior deployment as `PUT 502` with matching webhook probe `POST 404`. The old
connect flow persisted credentials only after payOS confirmed the callback,
so its probe could not load an Owner checksum key and was rejected as
`PAYOS_WEBHOOK_ORDER_NOT_FOUND`. The old service did not preserve the wrapped
SDK error details, so a specific payOS provider code cannot be recovered from
those retained logs. The handshake fix is deployed to Staging as
`dpl_Fe5HrWJ5REQNz4y3wYEH4eX223JN`; it stores a pending encrypted envelope,
accepts only a signed probe during that attempt, records only a verification
marker, and promotes the credentials after payOS confirms. The full Backend
suite passed 78/78 on Auth and Firestore Emulators. Owner AppRouter acceptance
passed against the new HTTPS deployment; channel remains disconnected and no
payment link or transaction was created.


## payOS final acceptance and Production deployment — 2026-12-30

The real Staging payment for payOS order `492243288` was already confirmed at
10,000 VND. The final read-only AppRouter acceptance used that same Staging
invoice on iPhone 17 Pro (Owner) and iPhone 17 (Tenant); it did not create a
checkout or payment. Both roles saw `PAID`, total/paid 10,000 VND, remaining 0,
one PAYOS transaction, the online-payment label, and no Tenant retry-payment
button. Owner detail and Tenant detail now subscribe to Firestore invoice
changes, and their cubit subscriptions cancel on disposal.

The latest Backend Production deployment is `dpl_BGLUG1YykKmeDtS5H55YTEKhRurV`,
source manifest SHA-256 `04cc964342ae0e7103ec1869e77ad10fc6851e4d2dbd84626b4fc9db4a774719`.
The live alias returned ready + Firestore ready + writes enabled.
`/api/health/payos` returned all four configuration booleans true; public return
and cancel pages returned 200, Owner channel without a Firebase token returned
401, and an unsigned webhook probe returned 400. Production Rules were not
deployed. The verified live Ruleset remains
`340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256
`faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`; an exact
backup is recorded in `docs/firebase/backups/`. The local candidate SHA
`11213f94609b4477ce379796132b982ed3c4663089a19843cbb4e08e52224de2` differs,
so it was not promoted.
The candidate differs only by requiring an active contract on TenantLinkInvitations. A read-only Production inventory found one pending invitation without `contract_id`, so the tested candidate was held rather than stranding it; no Production document was edited.

A fresh AES-256 keyring and three HTTPS callback settings exist only as Vercel
Production Secrets. Their values were not output or checked into source. No
Owner payOS credentials were copied from Staging, no Production Owner channel
was connected, no webhook was registered/switched, and no Production payment
link or transaction was created. The Owner must connect a Production channel
from the app after verifying it is intended for RentFlow: payOS
`confirm-webhook` can replace another callback on that channel.
Owner channel verification and checkout cancellation now use persistent
Firestore limits (5/Owner/60 seconds and 10/Owner+invoice/60 seconds). The
generic IP limiter remains per Vercel instance; no paid shared-cache service
was introduced. Backend tests pass 79/79 after this change.
