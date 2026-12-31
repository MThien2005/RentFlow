# RentFlow data deletion lifecycle

Updated: 2026-12-29

## Invariants

- A destructive operation is allowed only when no known business dependency or
  history points to the target. Otherwise the record is archived, paused,
  ended, cancelled or revoked while history remains.
- Never cascade-delete contracts, invoices, payment transactions, utility
  readings, maintenance requests or recipient history.
- The authenticated Backend derives the actor and Owner from Firebase Auth and
  RentFlow identity records. Client-supplied role, Owner, actor or Tenant IDs
  are not authorization claims.
- Backend-owned lifecycle mutations use a Firestore transaction and write a
  `DataLifecycleAudits` record with the state change. Flutter has no direct
  Firestore write fallback when an API call fails.
- Firestore Rules continue to deny direct Client SDK deletion for API-owned
  data. Manager assignment and invitation changes remain guarded by their
  existing Owner-only Rules and transaction/batch flow.

## Implemented operations in the current workspace

| # | Data | Safe action | Enforcement / preservation |
|---:|---|---|---|
| 1 | Room | Delete only a dependency-free room; otherwise archive it. | Checks ownership, active/occupied state, unpaid invoices, lock, payments, readings, contracts, applications and open repairs. Archived rooms cannot receive new contracts. |
| 2 | Property | Delete only a dependency-free property; otherwise mark `INACTIVE`. | Checks rooms, contracts, invoices/payments, rates and subcollection locks, services, readings, repairs and Manager assignments/invitations. Active contract, occupied room, unpaid invoice, open repair or effective Manager scope blocks the action. |
| 3 | Contract | Do not delete through the current product schema. | Contracts become active on creation; active contracts must use termination, and ended contracts remain history. No draft status is invented. |
| 4 | Invoice | Delete eligible unpaid invoice through existing Billing API. | Owner-only transaction removes invoice/details and related notices, audits the snapshot and adjusts summary; paid/part-paid invoices are blocked. |
| 5 | Tenant profile | Delete only an unused, unlinked profile; otherwise set `profile_status: ARCHIVED`. | Checks `tenant_id` and legacy `representative_tenant_id` contract references, invoices, payments, repairs, pending link invitations and phone indexes. Users/Auth accounts and historical records are not deleted. |
| 6 | Service | Delete unused service; otherwise pause it and close open applications. | Checks AppliedServices, InvoiceDetails and embedded invoice `line_items` snapshots. Manager cannot remove Owner-shared services. |
| 7 | Utility rate | Delete unused current rate; otherwise end its effective period. | Checks readings, InvoiceDetails, embedded invoice snapshots and the property rate lock; restores a verified previous rate when possible. |
| 8 | Utility reading | Delete only an unreferenced meter reading. | Owner or an assigned Manager with `utilityReadings`; checks owner/property/room, invoice snapshots, adjustments, later-period chain and reading lock. |
| 9 | Maintenance request | Tenant may cancel only own linked `PENDING` request. | Backend validates profile, contract, room and property, updates request/audit/Owner notice atomically. Later statuses and history are retained. |
| 10 | Manager | Owner may suspend or permanently revoke an activated assignment. | Existing Owner assignment flow/Rules; revocation blocks effective access and preserves account, assignment and audit history. Pending invitation can be revoked. |
| 11 | Notification | A recipient may delete their own personal notice. | Backend checks recipient identity. A synthetic Manager event is hidden with an owner/Manager-scoped read marker; source business records remain untouched. |
| 12 | Invitation | Owner may revoke Manager or Tenant-link invitation. | Existing Owner-authorized transaction/batch and Rules; status changes preserve invitation history and make the code unusable. |
| 13 | Overall regression | Targeted plus full tests required before rollout. | Emulator suites are fail-closed against the exact candidate path; production rollout has not been authorized by test results alone. |

## API and Flutter paths

The lifecycle routes currently implemented in source are:

- `DELETE /api/lifecycle/properties/:propertyId`
- `DELETE /api/lifecycle/rooms/:roomId`
- `POST /api/lifecycle/rooms/:roomId/archive`
- `DELETE /api/lifecycle/tenants/:tenantId`
- `DELETE /api/lifecycle/services/:serviceId`
- `DELETE /api/lifecycle/properties/:propertyId/utility-rates/:rateId`
- `DELETE /api/lifecycle/properties/:propertyId/utility-readings/:readingId`
- `DELETE /api/lifecycle/notifications/:notificationId`
- `POST /api/lifecycle/maintenance/:requestId/cancel`

Flutter follows Page → Cubit → UseCase/Repository → `LifecycleApiDataSource` →
Backend. The API does not trust client resource ownership. Manager utility
reading calls are checked twice: Flutter filters the assigned scope for UI and
Backend reloads current assignment/status/permission before mutation.

## Contract deletion policy

There is no safe deletable contract state in the current schema. Creation
transactionally occupies the room and sets `contract_status: ACTIVE`; the other
supported state is `ENDED`, which is historical. Therefore no delete endpoint
or UI action is added. The Owner must use the termination flow for an active
contract. Existing invoice and payment history remains queryable by the old
Tenant and Owner.

## Verification and rollout status

Backend lifecycle code is deployed to Staging (`dpl_8r5VzTUqTMdaL9AWzT3P9RbMziyp`)
and Production (`dpl_78Axdj4iDpv7gw6RvUcZnvA8wKwf`). Production readiness was
verified after deployment: environment `production`, Firestore ready, writes
enabled. The current Production Rules release is `340dbb1e-3018-4c96-a32d-30c5d80a9951`,
with SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
The Rules candidate was deployed only after the same exact hash passed the
Staging Rules suites and lifecycle acceptance. No Production business record
was created, edited, migrated or deleted.

The property-deletion transaction checks Owner-scoped Manager assignment and
invitation roots plus the exact nested property membership document. This
avoids requiring a new Firestore collection-group index while still checking
legacy nested membership. Full test counts and remaining gates are recorded in
`docs/progress/data-deletion-lifecycle-2026-12-29.md`.

No data migration was needed for these lifecycle routes. The exact-byte
pre-deploy Production Rules backup and rollback config are recorded in
`docs/progress/data-deletion-lifecycle-2026-12-29.md`.
