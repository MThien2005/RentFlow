# RentFlow Owner Maintenance Firestore Integration

Date: 2026-12-04

## Decision: BLOCKED

The Owner Maintenance Firestore data source, repository, Owner Rules proposal, and focused tests are implemented. The application is not yet connected to that repository: the shared provider in `lib/app/rentflow_app.dart` still supplies `MockOwnerMaintenanceRepository`. That file is outside this task's edit scope. Production Rules were not deployed, as required. The live Owner flow therefore still uses mock data and cannot be reported as ready.

## Production baseline and schema

The latest Production Rules were read directly from Firebase project `rentflow-2026` during this task. The current release remains ruleset `1170d2b7-7a5b-4384-9e45-a6b05c44a470`, SHA-256 `a82efb25c9459de66a6c0704b0fc5db4d9399bf031c9fe860dbc5ef9b7d4dc04`. A durable copy is at [production-baseline-1170d2b7-7a5b-4384-9e45-a6b05c44a470.rules](production-baseline-1170d2b7-7a5b-4384-9e45-a6b05c44a470.rules).

The one Production `MaintenanceRequests` document inspected is test data. It contains `request_id`, `property_id`, `room_id`, `tenant_id`, `title`, `description`, `request_status`, `created_at`, `completed_at`, `image_url`, `manager_id`, and `resolution_note`. Its links do not resolve to a matching current Property, Room, Tenant, or active Contract, so it was not used as a valid fixture or changed. The Owner reader joins the Tenant using its business `tenant_id` within the authenticated Owner's Tenant records; it does not substitute the Firebase UID.

That document did not contain `issue_type`, priority, `updated_at`, an acceptance timestamp, or repair cost. The code leaves these unsupported values unavailable instead of fabricating them. The existing Owner screen has no controls for assignment, resolution notes, or cost, so those operations were not added.

## Behavior implemented

- Reads Owner Properties, Tenant profiles, Rooms, and MaintenanceRequests from the server, scoped by the authenticated Owner and `property_id`.
- Maps request, room, property, and Tenant business ID without changing the existing screens or filter controls. Results are sorted newest first; current search, property filter, and status filter operate on loaded Firestore data.
- Shows a valid HTTP(S) `image_url` in the existing image card. It does not create Storage objects, store Base64, or require a billing upgrade.
- Uses the existing status lifecycle: `PENDING → PROCESSING` or `REJECTED`, then `PROCESSING → COMPLETED` or `REJECTED`. A Firestore transaction rechecks the latest status before writing. Completion records `completed_at`; the page reloads the committed detail and the list reloads when returning from detail.
- Permission and data errors remain error states; they are not converted to an empty list. Duplicate status actions are ignored while an update is in progress.

The collection Rules in Production currently have no `MaintenanceRequests` match. The separate [Maintenance proposal](../../../firestore.maintenance.proposed.rules) is based on the exact Production source plus one Owner-only Maintenance block. Removing that block from the proposal reproduces the saved baseline byte-for-byte. Proposal SHA-256: `1143ccca16c752beee7c4509165c9e0f02ef35eae73796c611bc1089db7aa27f`.

The new Rules allow authenticated, verified, active Owners to read requests whose `property_id` resolves to a Property owned by their UID. Updates require the same scope, matching document/request ID, immutable request identity, and a supported status transition. Create and delete remain denied; Tenant, Manager, anonymous, unverified, disabled, and other-Owner access is denied. Other Rules in the baseline were not modified.

## Remaining application integration

`lib/app/rentflow_app.dart` currently provides `MockOwnerMaintenanceRepository` at its Owner Maintenance provider. To connect the implementation after the shared-file owner approves the handoff, replace that provider creation with:

```dart
create: (context) => FirestoreOwnerMaintenanceRepository(
  FirestoreOwnerMaintenanceDataSource(
    FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
  ),
),
```

Add imports for `FirestoreOwnerMaintenanceDataSource` and `FirestoreOwnerMaintenanceRepository` in that file. Its existing Firebase Auth, Firestore, and `FirebaseEnvironment` imports are already present. The router already consumes `OwnerMaintenanceRepository`, so no Router change is required.

The proposal also needs a separately approved Production Rules deployment before the live authenticated client can read or update these documents. Neither this DI change nor a deploy was performed. Tenant-side request creation remains mock-only and must be coordinated separately; this Owner proposal intentionally grants no request-create permission.

## Verification

| Check | Result |
|---|---:|
| Maintenance Flutter tests | 8/8 PASS |
| Maintenance Auth + Firestore Rules Emulator tests | 5/5 PASS |
| Contract, Tenant Linking, and Service Rules regressions on the Maintenance proposal | 34/34 PASS |
| Full `flutter analyze` | PASS, no issues |
| `git diff --check` | PASS |
| iPhone Simulator test | Not run: CoreSimulatorService reported an invalid connection; no Simulator was available |
| Production writes or Rules deployment | None |

The Rules tests cover owned-property reads and filtered queries, supported lifecycle updates, cross-Owner isolation, Tenant/Manager/anonymous/unverified/disabled denial, immutable identity, forbidden fields, create/delete denial, and terminal-state reopening denial. The fixture was corrected to seed real Firestore values through the Admin SDK rather than REST wire-format maps.

## Files added or changed for this task

- `lib/features/maintenance/domain/entities/owner_repair_request.dart`
- `lib/features/maintenance/data/models/owner_repair_request_model.dart`
- `lib/features/maintenance/data/datasources/firestore_owner_maintenance_data_source.dart`
- `lib/features/maintenance/data/repositories/firestore_owner_maintenance_repository.dart`
- `lib/features/maintenance/presentation/bloc/owner_maintenance_detail_cubit.dart`
- `lib/features/maintenance/presentation/pages/owner_maintenance_detail_page.dart`
- `lib/features/maintenance/presentation/widgets/owner_maintenance_widgets.dart`
- `test/features/maintenance/owner_repair_request_model_test.dart`
- `test/features/maintenance/owner_maintenance_cubit_test.dart`
- `integration_test/maintenance_owner_rules_test.js`
- `firestore.maintenance.proposed.rules`
- `firebase.maintenance.emulator.json`
- `docs/firebase/maintenance/production-baseline-1170d2b7-7a5b-4384-9e45-a6b05c44a470.rules`
- `docs/firebase/maintenance/IMPLEMENTATION_REPORT.md`

No shared app, Router, Core, Firebase config, Tenant, Room, Contract, Property, Service, or Production file was edited by this task.
