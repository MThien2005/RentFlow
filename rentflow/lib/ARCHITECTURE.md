# RentFlow application architecture

The app is organized by feature. Each feature follows Clean Architecture and
contains its own presentation, domain, and data layers. Presentation state is
managed with BLoC/Cubit, and domain repositories are implemented in the data
layer.

```text
lib/
├── app/
│   ├── router/
│   │   ├── app_router.dart
│   │   ├── app_routes.dart
│   │   └── owner_sections.dart
│   └── theme/
│       ├── app_theme.dart
│       └── app_theme_cubit.dart
├── core/
│   ├── constants/
│   ├── errors/
│   ├── network/
│   ├── utils/
│   └── widgets/
├── features/
│   ├── auth/
│   ├── dashboard_owner/
│   ├── service/
│   │   ├── presentation/
│   │   ├── domain/
│   │   └── data/
│   └── <feature>/
│       ├── presentation/
│       │   ├── pages/
│       │   ├── widgets/
│       │   └── bloc/
│       ├── domain/
│       │   ├── entities/
│       │   ├── repositories/
│       │   └── usecases/
│       └── data/
│           ├── models/
│           ├── datasources/
│           └── repositories/
└── main.dart
```

The authentication screen is implemented under
`features/auth/presentation/`. The app-wide light/dark mode is managed by
`app/theme/app_theme_cubit.dart`.

Owner Property uses `FirestorePropertyRepository`, backed by the shared
Firestore data source. It queries `Properties.owner_id` using the current
Firebase Auth UID and resets its Cubit when the auth session changes. Property
management and detail screens read room counts from the Owner Room Cubit.
Property detail also reads the selected property's room list from that Cubit;
contract and revenue values remain unconnected, and contract creation stays
disabled there.
The Owner Room Cubit and Owner Dashboard use Firestore-backed repositories
when Firebase is initialized. The dashboard queries only documents owned by
the authenticated Firebase UID and does not replace read failures with demo
values. Mock repositories are supplied explicitly by tests or the non-Firebase
preview path. The Owner Contract repository uses Firestore. Production Rules require room
locks for new contracts and new rooms; existing rooms must have a valid lock.
Production Rules permit an active
Owner to read, create and update their own properties and rooms belonging to
those properties. They do not grant property or room deletion.

Property images can be selected and previewed in the editor, but are not yet
uploaded or persisted. Existing `image_url` values are displayed when valid;
missing values are treated as no image. Production Rules currently reject
adding or changing `image_url`, so create and update deliberately leave that
field untouched. `PropertyImageRepository` is a storage interface only, not a
configured uploader; choosing a photo never implies it was saved.

## Owner contracts and rollout

The Owner contract form is opened from a vacant room. It selects owned
properties and rooms and confirms reuse of a phone-matched, Owner-owned tenant.
The repository creates the Tenant, phone index, Contract, lock update and Room
status update in one transaction. A contract is immediately effective and
occupies the room only when that transaction commits. The lock prevents a
second active contract even if the room status was changed separately.
Existing contracts without an Owner-scoped tenant display an unknown-tenant
placeholder; old tenants are not automatically linked or adopted.
The proposed Contract Rules require a Tenant's phone index to point back to
that Tenant. Before creation or reuse, the app reads the Owner's tenant
profiles and blocks when the phone is duplicated, the index is missing for an
existing profile, or the index and profile disagree. These cases require
trusted reconciliation; profiles without an `owner_id` are not adopted. This
Owner-scoped scan incurs reads proportional to the Owner's tenant count and is
not atomic with the transaction, so it does not guard against uncoordinated or
malicious writers.

The current Production Rules require a new Room and its empty lock to be
created together, and prevent
a room from becoming available without a reviewed lock or while its locked
contract is still active. The app writes a lock alongside a new room only when
built with `--dart-define=CONTRACT_ROOM_LOCKS=true`, which is now the default for the
deployed Production Room Rules. Old clients cannot create
rooms under these Rules. Rooms without locks cannot receive a contract.

Room creation checks existing room numbers within the property before writing;
this client-side check is not a concurrency-safe uniqueness constraint. A
successful write returns the created room without another document read, and a
subsequent inventory refresh failure is reported separately so the user does
not retry a successful creation.

Rules validate the normalized phone and compare its SHA-256 hash with the
lowercase index key for both new and reused Owner tenants. Firestore Rules'
hex output is uppercase, so the comparison uses `toHexString().lower()`.
Concurrent compliant creates use the same index document in a transaction.
This does not reconcile existing unindexed or duplicate tenants, protect
against privileged writers that bypass Rules, or make phone hashes secret:
phone numbers have low entropy and hashes can be guessed.

Before any Production rollout, an authorized administrator must plan a
maintenance window that prevents all legacy and new Room/Contract writes,
audit every room and its existing contracts, resolve conflicts and missing
links, and create trusted locks reflecting the audited records. The migration
must also address rooms created by older clients, and only then coordinate Rules
and compatible app rollout. No migration tool or Production approval is supplied
here. A missing, conflicting or unverifiable record must block migration rather
than be assumed empty. Existing tenant profiles without an Owner phone index
need separate ownership verification before reuse.

For a reviewed legacy room with no active contract, the proposed Rules also
permit its active Owner to create an empty lock if a trusted administrator has
first written `ContractRoomLockAuthorizations/{roomId}` with the matching
`owner_id`, `property_id`, `room_id`, `status: NO_ACTIVE_CONTRACT` and
`reviewed_at` timestamp. Clients cannot read or write these authorizations.
Rules cannot query all legacy contracts or independently verify this assertion:
creating authorizations is safe only after auditing all contracts and freezing
all legacy, privileged and client writers until enforcement and migration are
coordinated. A room with an active legacy contract must instead have its lock
created by the trusted migration pointing to that contract; never authorize an
empty lock for it. Multiple active contracts, invalid data, or mismatched
ownership require manual resolution while writes remain frozen.

The app does not yet initialize authorized legacy locks automatically. A trusted
administrator can instead create the reviewed empty lock directly during a
write freeze. Recheck the room, Property ownership, all related contracts and
absence of a lock immediately before writing; an audit made earlier is not
sufficient. No migration or Production write is run by this proposal.

`firebase.contract-owner.production.json` points only to the Contract proposal.
Before rollout, preserve and verify the current release and Rules backup,
reconcile the Owner tenant indexes and room locks, and prepare a compatible app
build with the lock flag. Freeze all client and privileged Room/Contract writes
while rechecking and creating the reviewed lock, deploying only Firestore Rules,
and coordinating the new app. Verify actual Production reads and permitted
operations without writing test data. Release requires separate authorization.

Rollback is not seamless: the old Rules deny new Contract and lock operations,
and restoring them permits older Room writes without the new lock safeguards.
First freeze Room/Contract writes, retain all new records, restore the verified
previous Rules and a known compatible app without Contract writes or the lock
flag, and validate before reopening. Do not delete the new records to roll
back. Before a later forward rollout, audit any changes made under old Rules and
reconcile their locks and contracts again.

Contract Firestore errors identify the failed read or the transaction commit
and log only the operation name and Firestore error code. A rejected atomic
commit does not reveal which individual write was denied. With the current
Production Rules, the initial Owner phone-index read is denied before any
transaction; the contract query and the new writes also require the proposal.

## Features and related data tables

| Feature | Related tables |
| --- | --- |
| `auth` | `Users` |
| `user` | `Users`, `Tenants` |
| `house` | `Properties` |
| `room` | `Rooms` |
| `renter` | `Tenants` (Owner tenant management: list, detail tabs, add/edit; reads rooms/contracts/invoices through `RoomRepository`) |
| `contract` | `Contracts`, `Tenants`, `ContractRoomLocks`, `OwnerTenantPhoneIndexes` (Owner creation/list/detail use Firestore; Manager remains mock) |
| `service` | `Services`, `AppliedServices` |
| `utility` | `UtilityReadings`, `UtilityRates`, `Properties/{propertyId}/UtilityRateLocks/{utilityType}` |
| `bill` | `Invoices`, `InvoiceDetails` (Owner/Manager create and issue invoices through the Hybrid Backend API when `HYBRID_BILLING_API=true`; invoice lists and details remain Firestore reads) |
| `payment` | `PaymentTransactions` (cash confirmation and unpaid-invoice deletion use the Hybrid Backend API in API mode; reads remain Firestore) |
| `notification` | `Notifications` (Firestore stream, unread state, mark-read and invoice or maintenance navigation) |
| `assignment` | `ManagerAssignments`, `AssignmentPermissions` (Owner manager list/detail/form and permissions; mock repository only, no Firebase Auth account is created; use cases enforce Owner-only changes and `CheckManagerAccess` for manager scope) |
| `maintenance` | `MaintenanceRequests`, `Notifications` (shared Owner/Tenant documents, real-time Tenant status, atomic creation/status notifications) |
| `revenue` | Derived from `Invoices`; only paid invoices count as collected revenue (Owner report by period, source and property) |
| `activity` | `ActivityLogs` |

## Hybrid billing and contract termination (Emulator candidate)

The API implementation is in `backend/src/routes/billing.routes.js`, with
authorization middleware, controllers, `BillingService`, and
`BillingRepository`. It uses Firebase Admin SDK transactions and derives the
Owner from the authenticated Firebase UID mapping. For Manager issuance, the
assignment, assigned property and `bills` permission are checked again inside
the transaction. Client-provided role, Owner ID, payment status or actor ID are
not authorization inputs.

The deployed Hybrid Rules deny Client SDK writes to `Invoices`,
`InvoiceDetails`, `PaymentTransactions` and invoice-deletion audit documents.
These writes and contract termination must go through the Backend API. API
errors fail closed; repositories do not retry or fall back through the
Firestore Client SDK.

Property and Room lifecycle writes are routed through `LifecycleApiDataSource`,
never from Widgets. Backend checks ownership and dependencies inside a
Firestore transaction and writes `DataLifecycleAudits`; a dependency-free
object can be deleted, while one with history is retained as inactive or
archived. Client SDK delete remains denied. The lifecycle API also covers
Tenant profile removal/archive, Service removal, UtilityRate removal/end of
effect, safe deletion of an unused UtilityReading, personal notification
removal, and Tenant cancellation of a pending repair. Manager
invitation/assignment revocation and Tenant-link invitation cancellation
remain on their existing Owner-authorized Firestore transaction flows, with
Rules enforcing allowed status transitions. Contract deletion is intentionally
unavailable: RentFlow creates contracts as immediately active, so there is no
safe draft-only target to delete; termination keeps contract and financial
history.

`FirebaseEnvironment` selects safe compile-time defaults: a normal
`flutter run` selects Production, summary-backed billing and the Hybrid API
with `https://rentflow-backend-production.vercel.app`. `FIREBASE_ENV=staging`
selects the Staging project with both Hybrid flags off and no implicit API URL.
`FIREBASE_EMULATORS=true` takes precedence for Firebase project selection and
also defaults both flags off with no implicit Backend URL. Staging/Emulator
startup rejects an explicit URL pointing at the Production Backend. Each
setting can be intentionally overridden with `--dart-define`; Staging and
Emulator launches should pass their own API URL when the Hybrid API is enabled.
Contract creation, Firebase reads/realtime streams and unrelated operations
remain on their existing Firebase paths.

## Tenant linked profiles and multiple contracts

Firebase Auth UID, `Users/{documentId}`, `Tenants/{tenantId}` and
`Contracts/{contractId}` are separate identifiers. A Tenant account may be
linked through the existing one-time invitation flow to several Owner-scoped
Tenant business profiles. The Tenant dashboard and contract, invoice,
maintenance and notification repositories resolve the current account through
`AuthUidMappings`/`Users` and then read each linked profile within its Owner
scope. Ending a contract does not unlink or delete its Tenant profile, invoice,
payment or notification history. Linking another contract still requires a
new Owner invitation and Owner approval; matching email or phone never links a
profile automatically.

The Tenant dashboard presents one dashboard context per currently effective
contract and lets the Tenant switch contexts. The contract tab lists both
active and ended contracts, and keeps the invitation-link action available so
the same account can link another Owner's profile. A linked account with no
effective contract sees the new-link action and its contract history. These
presentation choices do not widen Firestore Rules: direct document and query
access remains scoped by the authenticated User document, linked Tenant
profile, Owner, Contract and invoice identity checks.

## Dependency direction

```text
presentation (BLoC/Cubit) -> domain (use cases and repository contracts)
data (data sources and repository implementations) -> domain contracts
```

Keep framework and storage details in `data`. The `domain` layer should not
depend on Flutter or on a specific backend. BLoC/Cubit calls use cases, while
the data repositories implement the interfaces declared in the domain layer.

## Current authentication flow

- Firebase Core is initialized at startup using an explicit `FIREBASE_ENV`.
  `production` selects `rentflow-2026` on the default Firebase app;
  `staging` selects `rentflow-staging-2026` on a named `rentflow-staging` app;
  debug-only `FIREBASE_EMULATORS=true` selects `demo-rentflow` on a named
  `rentflow-demo` app. Initialization verifies the configured Firebase
  `projectId` and fails closed on a mismatch. Firebase Auth and Firestore
  repositories use instances bound to `FirebaseEnvironment.app`, so a native
  default app or persisted Production session cannot silently become the
  Staging data source. Owner Service, UtilityRates and Dashboard have
  Firestore-backed repositories when Firebase is initialized.
- `functions/` contains older, undeployed callable prototypes, retained for
  reference but not used by Flutter Auth. The Spark flow uses Firestore
  Security Rules and an atomic client batch, with registration disabled until
  an administrator has protected legacy identities and enabled the setting.
  Manager provisioning and assignment authorization remain mock-backed.
  Tenant linking uses Firestore invitations and Owner approval; the linked
  business profile stores the mapped `Users` document ID, while Firebase UID
  remains the authentication and request identity.
- `app/router/AppRouter` is the single named-route entry point. Owner routes are
  guarded by the authenticated owner state in `AuthCubit`.
- `features/auth` uses `FirebaseAuthRepository` in the application and retains
  `MockAuthRepository` for explicitly injected tests. Profile access is
  read from `Users` through `AuthUidMappings`, not from the selected login tab.
  Active Owner and Tenant accounts receive business access; a Tenant without a
  linked business profile remains in the waiting state.
- During a new registration, the entered details stay in memory while email
  verification is pending. The app periodically reloads that same Firebase
  user and, once verified, atomically creates a `Users` account, UID mapping
  and email reservation. Tenant registration does not create a business
  `Tenants` document. Owner registration uses the same account schema with an
  empty phone number. Firestore Rules permit a self-declared Owner only when the separate
  `AuthRegistrationSettings/owner` switch is enabled. These Rules and the
  enabled switch were verified on production; a real registration has not
  yet been tested there. Existing roles cannot be changed by clients. If the process
  is closed, no draft is persisted; recovery requires entering the details
  again. Errors do not grant access. See
  `docs/firebase/AUTH_PRODUCTION_REPORT.md` for production status, required
  legacy-identity reservations and operational limitations.
- `features/tenant/` groups its dashboard, room, contract, bill, payment,
  maintenance, notification, and account modules separately. Tenant bill list
  and detail use `FirestoreTenantBillRepository`, which streams invoices for
  every linked business Tenant profile and reads the shared `Invoices` and
  `InvoiceDetails` documents. Invoice notifications use the Firestore
  `Notifications` stream and route to that shared invoice. No mock repository
  is selected by the app when Firebase is unavailable; mock billing data is
  used only when a test injects it explicitly. Payment and PDF download actions
  remain visual placeholders and do not perform transactions.
  `tenant/maintenance/` uses `FirestoreTenantMaintenanceRepository` for linked
  Tenant profiles, active-contract rooms, request creation and live request
  streams. Tenant and Owner read and update the same `MaintenanceRequests`
  document. Creating a request and its Owner notification, and each Owner
  status transition with its Tenant notification, are atomic Firestore
  transactions. The rules restrict Tenant reads to linked profiles and Owner
  writes to the supported status lifecycle. Attachments are unavailable until
  a real storage destination is configured; the form reports this instead of
  claiming a local image was uploaded. `tenant/account/` holds the Tenant profile screens
  (account, edit profile, settings). `FirestoreTenantAccountRepository` reads
  the account from `Users` through `AuthUidMappings` and updates only the
  account name and phone number; extended identity fields and notification
  preferences remain unavailable. Theme switching reuses `AppThemeCubit` and
  sign-out reuses `AuthCubit`.
  Sign-out remains available while the account profile is loading or unavailable
  (including Firebase users not present in the mock repository). On sign-out,
  the app clears the in-memory Tenant account and maintenance stores and removes
  authenticated routes. Firebase session restoration remains enabled at startup.
- Tenant contract screens use Firestore linked profiles and show contracts from
  every Owner. Production Rules do not permit Tenant reads of Room, Property,
  Owner User, or invoice data, so those values are displayed as unavailable
  rather than fabricated. Pull-to-refresh reloads the linked profiles and
  contracts after an Owner approves a link. The other Tenant mock features are
  outside the contract flow.
- `features/dashboard_owner` loads its summary through a domain use case and
  repository. `MockOwnerDashboardRepository` supplies local sample values only;
  it does not read or write Firebase or Firestore.
- `features/room` provides the Owner room list and detail routes. Its
  `RoomCubit` uses `FirestoreRoomRepository`: it loads Properties by the
  authenticated UID and queries Rooms by each owned `property_id`, without
  falling back to mock data on errors. Room create, edit and status update are
  implemented and permitted by Production Rules, though end-to-end use with a
  real account has not yet been verified. `firestore.room-owner.proposed.rules`
  matches the deployed Rules; its emulator configuration is for testing only.
  Room documents use the observed fields, with decimal area and
  the `MAINTENANCE` status explicitly approved; new documents do not add
  `floor` or `room_type`. The detail screen retains the designed layout and
  loads confirmed utility readings from Firestore. Owners can choose a period,
  use the preceding confirmed meter values, enter new readings and view history.
  The app-scoped mock Room repository is retained for unrelated mock features
  and is not the Owner Room Cubit's data source.
- `features/property` provides property management and property detail routes.
  `PropertyCubit` uses `FirestorePropertyRepository` in the app; mock
  repositories can be explicitly injected by tests. Property list, detail,
  creation and editing are Firestore-backed for active Owners. Room counts use
  the Owner Room Cubit; other business information is not yet connected and
  deletion is disabled.
- `features/service` provides the existing service list, search and filters,
  creation, scope selection, detail, edit, and pause/restore controls. The app
  injects `FirestoreServiceRepository`, which scopes `Services` to the signed-in
  Owner and uses `AppliedServices` to retain effective price periods per room.
  Service creation, price rotation, pause/restore, and lazy application to newly
  added in-scope rooms use Firestore transactions. It does not create or alter
  invoices; invoice counts remain unavailable rather than being fabricated.
  `MockServiceRepository` is retained only for explicit test injection. Deletion
  is not exposed by the existing UI and is denied by the proposal Rules.
- `features/utility` has Firestore-backed rate history and transaction logic,
  with `Properties/{propertyId}/UtilityRateLocks/{utilityType}` serializing the
  current electricity or water rate. The app injects this repository, but the
  feature currently has no rate-management page or route; its Cubit/data layer
  is not yet reachable from the Owner UI. The proposal Rules are not deployed.
- Owner contract, bill and maintenance flows use their Firestore repositories.
  Owner invoice creation loads the contract, Tenant profile, confirmed utility
  readings, effective utility rates and applicable services. It writes the
  invoice, detail snapshots and Owner/Tenant notifications atomically. Owner
  notifications stream from Firestore and navigate to the invoice. Revenue
  summary data remains mock-backed; this does not change invoice records.

## Manager module (`lib/features/manager/`)

- Manager demo access exists only in explicitly injected mock tests; the
  Firebase authentication flow does not grant Manager access.
- `app/router/manager_router.dart` handles every `/manager/*` route. Each page is wrapped by `ManagerGate`, which re-resolves the assignment (`ResolveManagerAccess`) and denies pending, suspended or unassigned managers.
- Data access goes through scoped decorators (`ManagerBillRepository`, `ManagerContractRepository`, `ManagerMaintenanceRepository`, `ManagerRenterRepository`, `ManagerScopedRoomRepository`). They check the granted `ManagerPermission` and filter to the assigned property in the data layer.
- Bill, contract and maintenance screens reuse the Owner pages/cubits with a Manager bottom bar and detail route; mark-paid and status updates are shown only when permitted.
- Renters are read-only for Managers. Notifications are derived from live (mock) data. Data is still mock; no Firebase.

## Room utility billing configuration

Rooms can store `electricity_billing_mode` (`BY_KWH` or `FIXED_PER_ROOM`)
and `water_billing_mode` (`BY_M3`, `BY_PERSON`, or `FIXED_PER_ROOM`). The room
entity owns this configuration, its Firestore model maps the persisted enum
values, and `SaveRoomUtilityBillingConfig` persists edits through
`RoomRepository`; Widgets never access Firestore directly. Missing fields are
read using the meter-based defaults. Invoice creation reads the modes from the
room catalog, records meter readings only for meter-based utilities, and uses
existing room-applied Services for fixed or per-person fees. The Rules proposal
`firestore.invoice-room-utility.proposed.rules` adds only validation and
allowlisted writes for these two room fields; it has not been deployed.

## Hybrid Backend production boundary

Invoice issue/delete, cash payment and contract termination are Backend-owned
write operations. Flutter repositories call HTTPS APIs; they do not fall back
to direct Firestore writes after API errors. Firestore remains the client read
and realtime source where Rules authorize it. Rules deny Client SDK writes for
API-owned billing and termination data, while Backend authorization resolves
Firebase UID through `AuthUidMappings` and `Users`, then checks Owner or
Manager assignment, permission, status and property scope server-side.

`CONTRACT_BILLING_SUMMARIES` is enabled only after the controlled migration.
The Production service identity is the project-scoped Vercel WIF binding; no
service-account key belongs in Flutter or the repository. Staging integration
credentials belong only in local `.env.staging.test` (ignored, mode `0600`)
and are injected by `scripts/run_staging_integration_test.js`; never supply
them to Production builds. See
[`docs/architecture/hybrid-production-cutover.md`](../docs/architecture/hybrid-production-cutover.md)
for the verified cutover, backups and fix-forward recovery boundary.

## Lifecycle operations

Property and Room removal, Tenant profile removal/archive, Service and
UtilityRate removal, safe UtilityReading deletion, personal notification
removal and cancellation of a linked Tenant's pending maintenance request use
the authenticated Hybrid Backend lifecycle API. The
Flutter flow is page → Cubit/use case → repository →
`LifecycleApiDataSource`; an API failure never falls back to direct Firestore
writes. The Backend re-reads current ownership, links, assignment and dependent
records in a Firestore transaction and records `DataLifecycleAudits` with the
state change. Tenant removal archives linked or historically referenced
profiles and deletes only an unused profile. Service, rate and reading
operations preserve invoice/application/adjustment/period-chain references.
Manager reading deletion rechecks the live assignment and `utilityReadings`
permission in Backend authorization. Notification removal deletes only a
recipient-owned record or writes a Manager-only hidden marker for derived
events; it never deletes the underlying maintenance, contract or invoice.
Tenant cancellation is only allowed from `PENDING`; a repeated cancel is
idempotent and later states are preserved. Firestore Rules continue to deny
Client SDK cancellation and deletion of MaintenanceRequests. See
[`docs/architecture/data-deletion-lifecycle.md`](../docs/architecture/data-deletion-lifecycle.md)
for the per-item scope and remaining rollout limits.

Property lifecycle Manager scope validation reads Owner-scoped assignment and
invitation roots, then reads the exact nested `properties/{propertyId}` member
document in the same transaction. It does not require a Firestore collection
group index; missing index configuration previously caused a Staging 500 and
was removed from this path.


## payOS online payments

The existing Owner setup screen and Tenant invoice screen keep UI concerns in
Presentation. Cubits call the Payment domain use cases; repositories call the
Backend API data source and never write provider state directly from a Widget.
The Backend authenticates the Firebase ID token, resolves the business profile
from `AuthUidMappings`/`Users`, checks Owner or Tenant scope, and derives the
invoice, balance and recipient from Firestore.

The Backend encrypts each Owner's Client ID, API Key and Checksum Key with
AES-256-GCM. The active keyring lives only in hosting secrets. A webhook is
validated with the Owner's checksum key and the official SDK, then the Backend
fetches the authoritative payOS payment request before applying it. One
Firestore transaction deduplicates provider references and updates the payment
order/lock, `Invoices`, `PaymentTransactions`, `ContractBillingSummaries`, and
notifications. A balance mismatch is retained as an unallocated payment for
reconciliation; it is never marked as paid and is not automatically refunded.
Firestore streams refresh the Owner and Tenant invoice details.

Production Backend deployment: `dpl_BGLUG1YykKmeDtS5H55YTEKhRurV`, source
manifest SHA-256 `04cc964342ae0e7103ec1869e77ad10fc6851e4d2dbd84626b4fc9db4a774719`. Production
Firestore Rules remain at their separately verified baseline; the local Rules
candidate was not deployed. No Production Owner channel is connected and no
Production payment has been initiated. See the Backend API and Production
operations guide for endpoint details and the safe Owner connection step.
