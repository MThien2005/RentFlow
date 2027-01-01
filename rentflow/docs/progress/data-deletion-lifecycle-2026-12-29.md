# RentFlow Data Deletion Lifecycle — checkpoint

Updated: 2026-12-30

## Current gate

**All 13 lifecycle groups have implementation and Staging acceptance; Production Backend and Rules rollout completed on 2026-12-30.** Production Backend deployment `dpl_78Axdj4iDpv7gw6RvUcZnvA8wKwf` is READY. Production Ruleset `340dbb1e-3018-4c96-a32d-30c5d80a9951` matches candidate SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`. No Production business document was created, edited, migrated or deleted.

## 13-item checklist

| # | Item | Code / policy | Focused verification | Integration / deployment |
|---:|---|---|---|---|
| 1 | Room deletion/archive | Backend transaction; Owner UI; direct Client SDK deletion denied. Historical room is archived; active contract/unpaid invoice blocks removal. | Backend lifecycle suite, candidate Rules suites, and Owner detail widget flow pass. | Owner AppRouter created/deleted an unused Staging room through HTTPS PASS. |
| 2 | Property deletion/archive | Backend checks financial, room, service, rate, reading, repair, lock and Manager/Invitation dependencies. Owner UI action is enabled and calls API. | Backend suite and new Owner property-menu widget test pass. | Owner AppRouter created a unique Staging property, removed its room, then deleted the empty property through HTTPS PASS. |
| 3 | Contract deletion | No delete operation is supported by policy/schema: contracts are ACTIVE at creation; ended contracts are history. Termination is the supported lifecycle. | Existing Backend termination and Rules regressions pass; no DRAFT status invented. | No delete endpoint by design; do not remove historical contracts. |
| 4 | Invoice deletion | Existing Hybrid API deletes only eligible unpaid invoices, details and related notice; writes audit and updates summary atomically. Paid/partial-paid is rejected. | Backend regression pass; previous invoice flow retained. | Owner AppRouter created then deleted a fresh unpaid Staging invoice via HTTPS. PASS. |
| 5 | Tenant profile | Owner API/UI hard-deletes only an unused unlinked profile; otherwise archives. Checks current and legacy contract references, financial/repair/invitation references and phone index. Never deletes Users/Auth. | Backend lifecycle suite pass. | Hosted Owner AppRouter acceptance PASS after resolving phone index query (see continuation below). |
| 6 | Service | Owner API/UI deletes only unused service; snapshots/history pause it and end active applications. Manager cannot remove shared Owner service. | Backend lifecycle suite pass. | Hosted Staging PASS: history service archived with all 5 AppliedServices retained; fresh paused/no-history service hard-deleted through Owner UI/API. |
| 7 | Utility rate | Delete unused rate and restore verified previous lock; end effective rate when a reading/invoice snapshot references it. | Backend lifecycle suite pass. | Hosted Owner AppRouter PASS for unused-rate delete and for referenced-rate archive. Archived rate and reading remain; rate interval ended, lock moved to previous, and Admin verified the audit. |
| 8 | Utility reading | Owner or Manager with live `utilityReadings` scope can delete only an unreferenced reading. Checks owner/property/room, invoice, adjustments, period chain and meter lock. | Backend lifecycle and candidate Rules deny-bypass suites pass. | Hosted Owner AppRouter PASS for unused electricity reading; history denial branches remain Backend-tested. |
| 9 | Repair request | Linked Tenant can cancel only own `PENDING` request. Later states and history remain; Owner notice updates. | Backend lifecycle and candidate Rules direct-SDK denial suites pass. | Hosted Tenant AppRouter PASS: request and authenticated actor changed; Admin verification confirmed Owner notification and matching owner/request IDs. |
| 10 | Manager | Existing Owner flow supports suspension/restore and terminal `REVOKED` assignment. Pending invite and active assignment have explicit revoke UI. Use cases send authenticated Owner Firebase UID, not Users document ID, to Manager repository. | Manager use case tests 5/5 pass with distinct IDs; candidate Rules revocation suites pass. | Owner revoked pending and active Manager through UI. Revoked Manager received API 403, SDK Property read denial and revoked UI on reauthentication. |
| 11 | Notification | Direct personal notice is removed only by recipient. Synthetic Manager events are hidden with scoped marker; source business event remains. | Backend lifecycle and candidate Rules suites pass. | Owner, Tenant and Manager personal notification deletion PASS through hosted Staging UI. Manager maintenance source remains `PENDING`; marker audit is consistent. |
| 12 | Invitation | Owner can revoke pending Manager invitations; Tenant-link invitation cancellation remains in existing authorized flow. Codes become unusable without deleting history. | Candidate Manager invitation Rules suite passes. | Owner UI changed a pending Manager invite to `REVOKED` and a Tenant-link invite to `CANCELLED`; Tenant profile and Contract were retained. |
| 13 | Overall regression | Clean Architecture and existing schema retained; no cascade deletion. Backend concurrent room-removal test verifies one delete + one audit under a race. Cross-owner/cross-tenant boundaries remain enforced. | Backend **50/50 PASS**; Flutter **177/177 PASS**; exact-candidate Rules baseline **137/137 PASS**; `flutter analyze` and `git diff --check` pass. Rules executable previously measured **221,774 bytes** for the same exact Rules SHA. | Staging AppRouter coverage includes empty room/property deletion, history archive, unpaid invoice deletion, profile/service/rate/reading, repair cancellation, manager/invitation/notification, contract-delete denial, cross-owner and cross-tenant. |

## Changes made in this continuation

- `backend/src/repositories/lifecycle.repository.js`: removed the Firestore collection-group query that caused a Staging `FAILED_PRECONDITION`. Property removal now reads Owner-scoped Manager/Invitation root records and the exact nested membership document in the same transaction. Scope lists at the verification bound fail closed.
- `backend/src/controllers/lifecycle.controller.js`: logs bounded Firestore `FAILED_PRECONDITION` metadata (code and limited message only), never request bodies, headers, tokens or document contents.
- `lib/features/property/presentation/pages/property_management_page.dart`: enabled the “Xóa nhà trọ” menu action that was disabled with “Tạm thời chưa khả dụng”.
- `lib/features/room/presentation/pages/room_detail_page.dart`: connected the existing “Xóa hoặc lưu trữ phòng” control to its already implemented safe lifecycle callback; the action is now reachable from the Owner screen.
- `lib/features/room/presentation/widgets/room_form_ui.dart`: made long property names truncate inside the room form dropdown instead of overflowing.
- `test/features/room/room_firestore_flow_test.dart`: verifies the removal affordance opens its confirmation dialog on the real-data screen path.
- Staging failures encountered and resolved: the old invoice fixture was rejected because it belonged to a retired UID; the first room journey then found the room control disabled, a narrow button overflow, and navigation to the property list after room deletion. The final Staging journey creates its own short-named test property/room, uses the currently authenticated Owner, removes the room, explicitly returns to the houses route, then removes the property. No existing business fixture was rewritten.
- `test/features/property/property_screen_state_test.dart`: regression opens Owner property menu, confirms removal and checks repository action/result.
- `integration_test/staging_live_session_acceptance_test.dart`: Staging-only Owner AppRouter test creates a unique empty property, deletes it through the authenticated HTTPS Backend API and checks absence through the Owner property-list query. Interrupted test-only fixtures are cleaned through the same API.
- The same integration test now runs invoice deletion against a newly issued unpaid invoice on Staging. The previous fixed seed invoice was tied to a retired demo Owner UID, so the current Owner was correctly denied direct reads under Rules. The new path issues through the real four-step UI/Backend flow, verifies the persisted unpaid invoice as its current Owner, opens detail and confirms deletion through the UI. No seed document was rewritten.
- `scripts/create_staging_utility_reading_fixture.js` creates one confirmed Staging electricity reading and its matching meter lock only after verifying the current Owner and an available room with no existing reading or meter lock.
- `integration_test/staging_live_session_acceptance_test.dart` now has a focused reading-delete path that verifies the fixture, opens Room Details → History in AppRouter, confirms the UI delete action, and checks the reading plus meter lock through Firestore server reads.
- `docs/architecture/data-deletion-lifecycle.md`, `backend/README.md`, `docs/api/hybrid-backend.md`, `lib/ARCHITECTURE.md`: rollout notes now reflect the actual Staging deployment and index-free Manager-scope verification.

## Verification results

- Flutter: **177/177 PASS** after the property-menu change.
- Backend: **49/49 PASS** under Auth/Firestore Emulator with the exact hybrid candidate config.
- Firestore Rules: **137/137 PASS** across separately configured exact-candidate core, Spark and maintenance suites. Rules source was not changed in this continuation.
- `flutter analyze`: PASS. `git diff --check`: PASS.
- Candidate: `firestore.hybrid.contract-termination.proposed.rules`, SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
- Official Rules API probe in Staging compiled that exact candidate to **221,774 bytes** (limit 256,000; **34,226 bytes** free). Probe used a non-default Ruleset/Release, read `getExecutable`, then deleted both probe resources. Active Staging `cloud.firestore` release was not changed.
- Staging: Owner AppRouter + Firebase Auth Staging + Backend HTTPS property create/delete acceptance **PASS**. Deployment `dpl_GFvHL9yDy4p4Hau18QncVbQzTL1y`; readiness reported Firestore ready and writes enabled. The fixture was deleted and the Owner-scoped list confirmed its absence.
- Staging: Owner AppRouter + Firebase Auth + Backend HTTPS unpaid invoice create/delete acceptance **PASS** on iPhone 17 Pro. The test issued `rfstg_room_paid_202708` with the active Staging Owner, confirmed `UNPAID` and zero paid amount, opened Owner invoice detail and deleted it successfully; the route closed after Backend completion. The old UID-bound `rfstg_invoice_unpaid` fixture was not modified.
- Staging: Owner AppRouter created a uniquely named, empty property and an `AVAILABLE` room, opened the room detail, confirmed and deleted the room through the HTTPS Backend, verified the room query was empty, returned to the property list and deleted the property through the same API. **PASS** on iPhone 17 Pro using the current Staging Owner. One earlier interrupted run left only a property/room created by this exact test prefix; the following run removed that named test fixture through the same authenticated APIs before proceeding. No other property was touched.
- Staging: Owner AppRouter opened room `rfstg_room_no_invoice`, selected History and deleted the newly created unreferenced confirmed electricity reading `rf_lifecycle_reading_1798564444572_oh18ji` through the HTTPS lifecycle API. The reading and matching meter lock were absent on Firestore server after the action. **PASS** on iPhone 17 Pro. The fixture builder chose a room only after confirming it had no readings or meter locks; no prior readings or invoice snapshots were changed.
- Latest Flutter regression after Room UI changes: **177/177 PASS**, including the new removal-dialog test; `flutter analyze` **PASS** and `git diff --check` **PASS**.
- Regression after the revised integration: `flutter test` **177/177 PASS**; the focused Owner property widget suite **8/8 PASS**; `flutter analyze` **PASS**; `git diff --check` **PASS**.
- iPhone 17 Pro and iPhone 17 remain booted. This new Staging deletion acceptance ran on iPhone 17 Pro; a new two-device deletion journey was not performed in this continuation.
- No Production Backend/Rules deployment, migration or business-data access occurred for lifecycle work.

## Continuation status (2026-12-30)

- Utility reading deletion now has Staging AppRouter/HTTPS acceptance for an unreferenced reading. Historical/invoiced/adjusted/chained-reading denial branches remain verified by the Backend regression suite; hosted UI denial acceptance has not yet run.
- Both Simulators remain booted. Emulator processes remain running. This acceptance used Firebase Staging and the HTTPS Staging Backend, not Emulator or Production.
- No Rules source changed, so the earlier exact-candidate Rules hash and suite evidence remain reusable. No Production operation occurred.
- Remaining hosted acceptance: active Manager revoke/access denial, old-Tenant cross-tenant denial against the replacement invoice/details, contract direct-delete denial, Manager scoped notification marker verification, and final Rules/Backend/Flutter regression. Production is not eligible for deployment before those and final security gates pass.

## Addendum — exact Staging Rules and final access checks, 2026-12-30

- Read the live Firebase Rules API before re-running the remaining UI checks. Staging had been running ruleset `b738e500-48fa-491a-827e-1d4e1fb05187`, SHA-256 `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`, rather than the current tested candidate. This mismatch invalidated cross-tenant and Manager notification attempts against that earlier release.
- Deployed only `firestore:rules` to `rentflow-staging-2026` from `firebase.staging.json`; no Production operation occurred. Read-back now reports ruleset `2e755ed8-5c6e-4b83-8ea9-11e418931345`, SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`, matching `firestore.hybrid.contract-termination.proposed.rules` exactly.
- Created `scripts/verify_staging_rules_release.js` to perform a read-only Rules API release/ruleset read and emit only project, Ruleset ID, hash and source bytes. It prints no credentials.
- Cross-tenant AppRouter/SDK acceptance passed on iPhone 17 against the read-back candidate: old Tenant direct reads of replacement profile, invoice and each InvoiceDetails are denied; the query for replacement-user InvoiceDetails is denied; the old Tenant's linked profile, contract and paid historical invoice remain accessible; the replacement invoice is absent from the old Tenant invoice list and its detail route displays the inaccessible/reissued state. Full test also invokes `FirestoreTenantBillRepository` on the old Tenant's linked profiles.
- The Staging cutover fixtures `rfstg_room_cutover_pre_202612` and `rfstg_invoice_paid` were synthetic migration test documents with their existing deterministic InvoiceDetails but missing `detail_ids`/`detail_count`. The guarded `scripts/normalize_staging_legacy_invoice_detail_ids.js` added only those metadata fields and `updated_at`, verified amount/status unchanged, and did not modify payments or detail documents. `scripts/create_staging_cutover_rehearsal_fixtures.js` now creates those metadata fields for future synthetic fixtures.
- Added a Staging Owner AppRouter check for ended contract deletion; on iPhone 17 Pro, the detail UI exposes no “Xóa hợp đồng” action, direct SDK delete is denied, and the ended contract remains. **PASS** against the exact Staging candidate.
- Manager notification acceptance against the exact candidate still needs to finish. Direct Manager assignment/scope and repair request reads passed, but the AppRouter route stayed before rendering its notification stream during the latest attempt. Diagnosis now waits for and distinguishes the ManagerGate loading state, stream error/empty state and rendered notice; no permission has been broadened.
- Active Manager revocation and post-revoke API/SDK/UI verification still need to run. Owner Manager invite acceptance is running at checkpoint update time. No Production migration, data write, Rules change or Backend deployment was made.

## Data/schema behavior

- No migration is required or was run.
- Existing schema reused; Backend audit entries use `DataLifecycleAudits`.
- Tenant profile archive uses `profile_status`, `archived_at`, `archived_by`; only an unused unlinked profile can be hard-deleted with its phone index in the same transaction.
- Property archive uses `property_status: INACTIVE`; room archive uses `archived_at` / `archived_by`.
- Manager, invitation, ended-contract and financial history are retained. No cascading removal of invoices, payments, readings or repairs occurs.

## Continue next

1. Finish Manager notification and active-Manager revocation acceptance, then verify old-Tenant cross-tenant and contract direct-delete denial paths using current Staging fixtures.
2. Run full Backend, Flutter, candidate Rules, analyze, diff check, Rules hash and executable measurement; then reevaluate deployment safety gates.
3. Only after all lifecycle acceptance is complete, freshly read the Production Rules baseline, make byte-exact backup and rollback plan, and evaluate deployment. The current Production deployment state was not reverified in this continuation.
4. Fix and rerun any failed tests. Do not weaken Rules or remove assertions to obtain PASS.

## Safety constraints

- Do not deploy or migrate Production before all required gates pass.
- Do not use Production writes for tests, reset Staging data, commit, or push.
- Keep the current candidate and existing backups intact.

## Addendum — Staging lifecycle acceptance, 2026-12-30

- Hosted Owner UI/API tenant profile deletion passed on an isolated unlinked profile. The first API attempt exposed a real Staging issue: a collection-group query for `OwnerTenantPhoneIndexes/phones` required an undeployed index and returned FAILED_PRECONDITION. Replaced that query with the exact Owner-scoped phone subcollection query. Backend lifecycle suite now includes the legacy phone-index case and passed 49/49; deployed only to Staging as `dpl_3dvNUuK2BWePxwFxuseyy29ZNzvQ`, alias `https://rentflow-backend-staging.vercel.app`. The new API request returned 200. No Production action.
- Hosted Owner profile/service/notification flow: profile deletion succeeded; a history-bearing service was safely archived, preserving all five AppliedServices records and ending their active intervals; Owner notice deletion succeeded. Synthetic unsupported notice types were normalized to a valid existing type in Staging fixtures only.
- Hosted Owner unused service deletion on iPhone 17 Pro passed for a fresh PAUSED/no-reference service created in Staging. Owner detail menu and confirmation invoked HTTPS lifecycle Backend; Owner service query no longer contained the fixture. One test-harness setup query against InvoiceDetails was denied by intentional Rules scope and removed; fixture IDs are unique and the Backend itself performs reference checks before delete.
- Hosted Owner utility reading deletion on iPhone 17 Pro passed for a fresh confirmed, unreferenced electricity reading with a matching lock. The UI invoked the HTTPS Backend and Firestore server reads verified both the reading and its lock were removed.
- Hosted linked Tenant repair cancellation on iPhone 17 passed using a fresh PENDING request attached to the replacement Staging Tenant's active contract. The actual Tenant detail UI confirmation invoked HTTPS Backend; Firestore server verified request status `CANCELLED` and the authenticated cancellation actor UID. A project-scoped Admin verification confirmed the Owner notification exists and matches the same request and Owner IDs; Tenant SDK did not read that Owner-only notice.
- Hosted Owner unused service deletion on iPhone 17 Pro passed using fresh paused service `rf_lifecycle_unused_service_1798564720049-1f02rg`; actual Service Details menu → confirmation → HTTPS Backend returned delete and the Owner-scoped service list no longer contained it. Initial harness run attempted an unscoped InvoiceDetails query and Rules correctly denied it; that redundant setup query was removed, while Backend remains authoritative for reference scanning. Rerun passed.
- Manager invitation acceptance exposed a Staging-specific identity bug: `AuthUser.id` is the Users document ID, while Owner scope in ManagerAssignments is Firebase UID. Changed Manager use cases to use authenticated `AuthUser.authUid` in production (mock-only fallback remains for mock sessions). Focused Manager use case tests passed 5/5 with distinct IDs. Owner UI created an invitation and then revoked it through the real detail screen; the Firestore document changed to `REVOKED` and the follow-up UI hid the revoke action. The activation code from that fixture was invalidated by the revoke.
- Hosted Owner unused utility-rate deletion on iPhone 17 Pro passed. A Staging Owner property with no prior electricity rate/lock received a fresh active electricity rate fixture; the actual invoice wizard opened at Electricity/Water, Owner tapped the delete-rate action, confirmed, and the HTTPS Backend deleted the rate and matching lock. The server-scoped rate query no longer contained the fixture. Backend regression covers a referenced rate being retained and ended.
- Current uncompleted gates: active Manager revoke and access denial after live UI change; Tenant invitation revoke; Manager/Tenant personal-notification acceptance; historical property/room archive acceptance; contract-delete blocking UI/API; cross-owner/cross-tenant lifecycle acceptance; complete final regression and Rules executable measurement; Production baseline/deploy gates.
- Rules source remained unchanged. Existing exact candidate SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538` and prior 221,774-byte executable measurement remain the baseline, subject to final hash verification.

## Addendum — Manager notification query and invite revoke continuation, 2026-12-30

- Manager notification AppRouter acceptance now passes on iPhone 17 using the active Staging Manager and exact live Staging candidate. It opened the real notification page, hid one maintenance-derived notification, and verified that the maintenance request remained `PENDING` while the per-manager hidden/read marker was written consistently.
- Root cause of the prior notification stream failure: the Manager notification repository queried every invoice for a property. Rules intentionally allow Manager reads only when the invoice belongs to the assignment Owner and has an issued status (`UNPAID`, `PARTIALLY_PAID`, `PAID`, `OVERDUE`). The broad query was denied when it included non-readable invoice states. The repository now filters the same Owner ID and allowed issued statuses. No Rules changed or widened.
- The acceptance helper now asserts Manager assignment subcollection and property ownership, and preflights the exact Owner-scoped invoice, contract, maintenance, Manager notice and read-state queries before navigating.
- A previous notification fixture had already been hidden by a completed earlier attempt, explaining why a subsequent UI run found no visible title. A new independent Staging maintenance fixture was created for the passing run; Admin verification returned `hidden=true`, `requestRetained=true`, `markerConsistent=true`.
- Updated Manager invitation revoke acceptance to select a pending lifecycle fixture or create a new one instead of treating an old revoked fixture as a fresh UI pass. Owner UI acceptance is currently running. Active Manager revoke and post-revoke sign-in/UI/API/SDK denial remain outstanding.
- No Production data, Rules, migration or deployment was touched. Current candidate Rules remain `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`; exact Staging release remains `2e755ed8-5c6e-4b83-8ea9-11e418931345`.
- The active Staging Manager notice UI test passed on a newly created request: exact notification title rendered, Owner/Manager scope checked, and deleting the notice wrote a hidden marker while preserving the request. This is an actual Manager AppRouter + Firebase Client SDK pass, not an Admin-only assertion.
- Owner AppRouter pending Manager invitation revoke also passed with a fresh pending invitation: UI confirmation changed the exact invitation to `REVOKED`, the detail UI removed the revoke action and showed the revoked state. An initial UI assertion raced Cubit refresh after the Firestore write; the acceptance now pumps until the refreshed state renders. No backend/rules weakening.
- Active Manager account revoke acceptance is now running; it will be followed by a fresh Manager sign-in checking hosted API 403, Firestore property denial and the revoked UI state.
- Active Manager revoke and post-revoke acceptance both passed: Owner UI changed the active assignment to `REVOKED`; the same Staging Manager account was then signed in through the isolated test harness, received 403 `MANAGER_REVOKED` from hosted `/api/auth/me`, was denied direct Firebase Client SDK read of its assigned Property, and the real UI displayed “Lời mời đã bị thu hồi”.
- Tenant invitation revoke acceptance is running on an isolated fixture contract/property/profile created in Staging. It uses Owner contract detail → “Xem yêu cầu” → pending invite → “Hủy lời mời”; the contract and unlinked Tenant profile remain and invitation state is expected `CANCELLED`.
- Tenant invitation cancellation passed through Owner AppRouter on a fresh isolated Staging property/room/contract/unlinked Tenant fixture. The invitation moved `PENDING` → `CANCELLED`; invitation tenant_id, Tenant profile and Contract remained intact.
- Historical room and property handling passed again on a fresh ended-contract fixture: Owner used the room detail and property card actions; room was archived, property became `INACTIVE`, and ended Contract and Tenant history were retained.
- Cross-owner Staging acceptance passed on the exact live candidate: direct Firestore Client SDK read of a foreign-owner Property was denied and the hosted lifecycle API refused deletion. Contract delete denial passed in the same UI run: no delete action appears for ended Contract, direct SDK delete is denied, and the Contract remains `ENDED`.
- These results did not touch Production. Current Manager-notification query code change is local only; no Backend deployment needed.

## Final acceptance and Production rollout — 2026-12-30

- The prior continuation notes above that say acceptance or deployment is still
  running are historical snapshots. This section is authoritative.
- Focused Staging acceptance is complete for all implemented lifecycle groups:
  empty room/property removal, historical room/property archive, unpaid invoice
  deletion, unlinked/unused Tenant profile removal, service delete/archive,
  unused and referenced UtilityRate handling, unused UtilityReading removal,
  Tenant repair cancellation, active and pending Manager revocation, Tenant
  invitation cancellation, personal notifications, cross-owner denial,
  cross-tenant invoice/detail denial, and ended-contract deletion denial.
  Staging actions used AppRouter, Firebase Client SDK, Firebase Auth and the
  HTTPS Backend; independent server reads verified the changed or retained
  documents. Candidate-dependent source was unchanged between those passes.
- A final Flutter regression passed **177/177**. Backend regression passed
  **50/50** with Auth/Firestore Emulator ports 9299/8299. The exact Rules
  candidate passed the configured Rules suites **137/137**. `flutter analyze`,
  `git diff --check`, Node syntax checks and candidate hash checks passed.
- Exact Rules candidate:
  `firestore.hybrid.contract-termination.proposed.rules`, SHA-256
  `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`,
  147,836 source bytes. The same exact candidate's official Firebase Rules
  executable measurement is **221,774 bytes** (34,226 below the 256,000-byte
  limit). The active Staging Rules release is
  `2e755ed8-5c6e-4b83-8ea9-11e418931345` and read-back matched this hash.
- Before Production deployment, the live Rules API returned Ruleset
  `5698fbea-3690-44bc-9673-8af57077fa49`, SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
  Byte-exact backup (verified SHA) is
  `docs/firebase/backups/rentflow-2026-5698fbea-3690-44bc-9673-8af57077fa49-20261229T203125Z.rules`.
  Rollback config is `firebase.lifecycle-production.rollback.json`; rollback
  command: `npx firebase-tools@latest deploy --only firestore:rules --project
  rentflow-2026 --config firebase.lifecycle-production.rollback.json
  --non-interactive`. Do not use this rollback after a Hybrid business write
  without the coordinated Hybrid-safe recovery plan.
- Backend source manifest SHA-256 (37 source, test and manifest files, excluding
  credentials and generated files):
  `6674e7b6dcf51787973883022bf3d29ba1eeb3dfa8c7802156c7ed1644cb03f9`.
  Vercel Staging deployment is `dpl_8r5VzTUqTMdaL9AWzT3P9RbMziyp`;
  Production deployment is `dpl_78Axdj4iDpv7gw6RvUcZnvA8wKwf`. After deployment,
  the HTTPS Production readiness endpoint returned `ready`, `environment:
  production`, Firestore `ready`, `writesEnabled: true`.
- Firebase Rules Production deploy completed. A read-back through the Firebase
  Rules API returned Ruleset `340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256
  `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`, and a
  post-deploy exact-byte backup at
  `docs/firebase/backups/rentflow-2026-340dbb1e-3018-4c96-a32d-30c5d80a9951-20261229T204941Z.rules`.
- No Production business transaction, deletion, migration or test fixture was
  performed. Summary migration was not repeated. Production verification was
  read-only readiness plus Rules API source verification; signed-in Owner,
  Manager and Tenant API/UI sessions were not exercised in this turn.
- The first generic Vercel deploy command targeted the linked Staging project
  (`dpl_8r5Vz...`), not the Production alias. Its readiness remained explicitly
  `environment: staging`. The actual Production deployment then used the
  explicit `--project rentflow-backend-production` and was separately inspected
  and verified. No Production alias pointed to Staging.
- iPhone 17 Pro and iPhone 17 remain booted. A new two-device Production
  business-flow acceptance was intentionally not run because it would require
  signed-in Production sessions; no Production business data was touched.

## Invoice eligibility follow-up — 2026-12-30

- The invoice catalog now omits vacant and maintenance rooms, even if a stale
  `ACTIVE` contract document remains. This prevents the picker from offering a
  room that the authoritative Backend will reject.
- Room detail now reports `Phòng chưa có hợp đồng thuê hợp lệ.` for a vacant
  room. An active room still requires a valid matching contract and Tenant
  profile; a RentFlow account link is not required.
- Backend billing transaction returns `ROOM_NOT_OCCUPIED` before any invoice,
  detail, notification, or summary write for a room that is not `OCCUPIED`.
  Archived room/property and inactive contract cases also return specific
  Vietnamese conflicts. Final settlement remains allowed through the existing
  path while the contract is still active and the room occupied.
- Regression: Backend **55/55 PASS** against the configured demo Auth and
  Firestore Emulator; Flutter **187/187 PASS**; targeted room/billing tests
  **17/17 PASS**; `flutter analyze` and `git diff --check` pass.
- Firestore Rules were not changed; candidate SHA-256 remains
  `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
  Backend Staging deployment `dpl_933RopBRYMMpZ658muazcpH6TpPb` is READY and
  `/api/health/ready` returned Staging/Firestore ready with writes enabled.
  AppRouter acceptance was rerun on iPhone 17 Pro, but failed before it reached
  invoice creation: `getCatalog` remained loading for 10 seconds and Cubit's
  `errorMessage` was null. This is an outstanding Staging UI/catalog load
  blocker, not a successful acceptance. The Staging deploy contains the new
  Backend source; no Production deploy or data change was made.

## Continuation — contract deletion and invoice acceptance, 2026-12-30

- Re-ran Tenant archived-history acceptance on iPhone 17, Staging Auth and
  Firestore, with the real Staging HTTPS Backend. The linked old Tenant can
  open the archived/ended Contract and historical paid Invoice, but the SDK
  denies reads of the active replacement Contract and its Tenant profile.
  `AppRoutes.tenantContract` rendered the archived history card. **PASS**.
- Re-ran Owner invoice deletion acceptance on iPhone 17 Pro against a fresh
  Staging fixture. The real AppRouter wizard loaded, the invoice was issued
  through HTTPS, then cancelled after payment. Firestore verification showed
  `CANCELLED`, retained amount and both PaymentTransactions, no active details,
  and summary count unchanged at zero. Reissue remained blocked for
  reconciliation. **PASS**.
- The previously reported catalog loading timeout did not reproduce. Added
  debug-only stage timing (no IDs or personal values) to the catalog reader.
  On the fresh fixture the catalog completed in about 1.9 seconds: inventory,
  services, applications, contracts, invoices, Tenant profile and utilities
  all completed. The UI proceeded through the invoice issue/cancel flow. This
  establishes successful current Staging behavior; it does not identify a
  proven root cause for the earlier transient 10-second wait.
- A Backend regression initially reported 61/62 because an old long-running
  Emulator retained audit documents for a static contract test ID. Changed
  that test to use a unique contract ID and clean up its audit. The rerun on
  Auth `127.0.0.1:9299` and Firestore `127.0.0.1:8299` passed **62/62**.
- Full Flutter regression passed **189/189** after the diagnostic addition.
  `flutter analyze`, `git diff --check`, and Node syntax validation passed.
- Current local/Staging Rules source
  `firestore.hybrid.contract-termination.proposed.rules` is SHA-256
  `11213f94609b4477ce379796132b982ed3c4663089a19843cbb4e08e52224de2`
  (148,893 source bytes). A direct Rules API read confirmed active Staging
  Ruleset `2357b69c-7525-434e-8e1d-4ac677b76e78` matches it. The historical
  221,774-byte executable measurement and 137/137 suite result in this file
  were for a different hash (`faa75cc...`), so they are not evidence for this
  current Staging candidate. Rules were not changed in this continuation.
- Read the active Production Rules release directly through the Firebase Rules
  API. Production remains Ruleset
  `340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256
  `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
  Created and byte-verified a fresh backup:
  `docs/firebase/backups/rentflow-2026-340dbb1e-3018-4c96-a32d-30c5d80a9951-20261230T091243Z.rules`.
  No Production Rules, Backend data, migration or business record was changed.
- The current Production Backend alias reports ready, with deployment
  `dpl_GeZ25zTFt7yGrcm3F6CuuWSDUyFR` (Vercel inspect: READY; health endpoint:
  Firestore ready, writes enabled, environment production). This continuation
  did not redeploy it because app/backend production source was not changed;
  only a test ID and debug-only Flutter tracing changed locally.
- No new Rules deployment is justified from this run: Staging’s current
  `11213f...` candidate differs from Production’s `faa75c...`, and the recorded
  137/137 Rules suite is for the latter hash. Do not promote `11213f...` until
  the exact candidate passes Rules regression and executable-size checks.
- Both iPhone Simulators remain booted. Production checks were read-only.

## Production Backend deployment verification — 2026-12-30

- The Vercel Production alias had been pointing at a deployment created before
  the latest Staging-tested contract repository source. Deployed the current
  Backend source to the explicit Vercel project `rentflow-backend-production`
  after the 62/62 Backend suite and hosted Staging acceptance passed.
- Deployment: `dpl_FqenD6ceDLRwvGfj3rVnxtzfGMf5`, target `production`,
  `READY`; alias `rentflow-backend-production.vercel.app` points to it.
- Source manifest SHA-256: `aa1b5d8cbfe8125e6d9c1974ebf543fe1cb4f08ff34874f75b9e564e481535e8`
  (32 runtime/config/documentation source files; `.env*`, tests and generated
  files are excluded by `backend/.vercelignore`). Vercel dry-run confirmed
  `.env`, `.env.example`, `.vercel`, `node_modules`, and Backend test files are
  ignored. No credential values were passed as deploy arguments.
- Post-deploy `GET /api/health/ready`: HTTP 200, `environment=production`,
  Firestore ready, writes enabled. Vercel inspect confirmed the new deployment
  is READY and owns the Production alias.
- No Production invoice, contract, payment or other business document was
  written or deleted. Firestore Rules were not redeployed; Production remains
  on Ruleset `340dbb1e-3018-4c96-a32d-30c5d80a9951` / SHA
  `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
- The current Staging/local Rules candidate remains SHA `11213f...`, different
  from Production. It was not promoted. Any future Rules rollout needs a
  regression and executable-size result for that exact hash.
