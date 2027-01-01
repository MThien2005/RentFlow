# RentFlow contract termination — progress checkpoint

Checkpoint: 2026-12-24 (Asia/Ho_Chi_Minh)

## Completed in this work session

- Added `ContractBillingSummaries/{contractId}` handling to the Owner contract repository:
  - initialize an empty summary atomically with a newly created contract;
  - update invoiced balance atomically when issuing an invoice;
  - update balances atomically when deleting an eligible unpaid invoice;
  - update paid/outstanding balances atomically when recording a cash payment;
  - require a migrated, initialized, zero-balance summary before termination and mark its terminal operation in the same transaction.
- Added a separate, non-production candidate at `firestore.contract-termination.proposed.rules` based on the current Manager candidate. It denies client access to migration locks and constrains summary creation/updates to contract creation and matching invoice/payment/deletion/termination operations. The latest unverified hardening also requires issue/payment backing documents to be newly created and prevents client summary initialization for an existing contract.
- Added an Admin SDK migration utility at `scripts/migrate_contract_billing_summaries.js`. It is Emulator-only, supports read-only dry-run, apply and guarded rollback, validates invoice/payment totals and relationships, and retains a lock when it encounters inconsistent data.
- Added Emulator tests for legacy contracts with no invoices, unpaid invoices, partial/full payments, idempotence, guarded rollback and invalid legacy data.
- Added/updated Rules coverage for contract creation, termination and invoice summary transitions.
- `git diff --check` passed at checkpoint.

## Files touched for this task

- `lib/features/contract/data/repositories/firestore_owner_contract_repository.dart`
- `lib/features/bill/data/repositories/firestore_owner_invoice_repository.dart`
- `firestore.contract-termination.proposed.rules`
- `firebase.contract-termination.emulator.json`
- `scripts/migrate_contract_billing_summaries.js`
- `integration_test/contract_billing_summary_migration_test.js`
- `integration_test/contract_termination_rules_test.js`
- `integration_test/contract_owner_rules_test.js`
- `integration_test/invoice_owner_rules_test.js`

The workspace already contains many unrelated pending changes from earlier RentFlow work. None were reverted.

## Current test results

The latest combined Emulator run was:

```text
node --test integration_test/invoice_owner_rules_test.js \
  integration_test/contract_termination_rules_test.js \
  integration_test/contract_billing_summary_migration_test.js \
  integration_test/contract_owner_rules_test.js
```

- 50 passed, 8 failed (58 total).
- Contract creation, the migration cases and the basic termination Rules cases passed in that run.
- The failing invoice cases hit Firestore Rules' 1,000-expression evaluation limit during multi-document invoice issue/delete transactions. This is a real blocker; do not deploy this candidate until the Rules are refactored and the entire required regression suite passes.
- After that run, issue/payment summary guards were tightened to reject reusing existing invoice/payment documents, and summary creation was tightened to require a new contract in the same atomic write. These final edits have **not** yet been rerun.
- No full Flutter suite, `flutter analyze`, full Rules regression or real two-Simulator termination UI test was completed in this session.

## Incomplete work and blockers

1. Reduce Rules expression usage for invoice transactions without weakening invoice-line, payment or balance validation; then rerun all invoice/termination/migration suites and broader regressions.
2. Add explicit coverage for forged summary initialization, old-document reuse, multiple invoice writes in one batch, partial/full payment termination, and concurrent invoice/payment/delete versus termination.
3. Finish the termination choice flow: explicit Owner confirmation for no final invoice, persisted decision in termination history, and final invoice wizard context (contract, tenant, period and actual move-out date) with correct prorating and duplicate protection. The existing page currently exposes the ordinary invoice wizard and does not yet persist the Owner's final-invoice decision.
4. Expand migration validation/tests for the exact current payment schema and concurrency boundary. The script is presently Emulator-only and has not been run against Production.
5. Verify the current Production Ruleset and SHA-256 through Rules API, prepare a production-matching backup/rollback, and propose an ordered deploy/migration plan. No Production API check, write, migration or deploy was performed here.
6. Run AppRouter/Firestore Emulator termination tests on both iPhone Simulators and the Flutter regression suite.

## Rules and migration status

- Candidate: `firestore.contract-termination.proposed.rules` (not deployed).
- Production baseline from the task text (`bb41d819-6896-4341-a6c3-d435f5fdf8c8`, local snapshot SHA `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`) is only a reported baseline; it was not verified through Firebase Rules API in this session.
- Migration script modes are `dry-run` (read-only), `apply` (Emulator-only with per-contract lock) and guarded `rollback`. No migration data was written in Production. Emulator apply/rollback behavior is covered by the added tests.
- Production migration and deployment remain explicitly pending approval and complete regression.

## Safe stop state

- The Emulator test command for this work completed and shut down its own emulators.
- Other leftover Firebase Emulator processes observed during shutdown were stopped. A final process check found no active `firebase emulators`, Node test, Flutter test/build/analyze, Dart test or `xcodebuild` process.
- No Production data was read or written by this task, and no Rules were deployed.
- No Git commit or push was made.

## Continuation update — 2026-12-24

The workspace was resumed without reverting any existing changes. The new status remains broad and includes unrelated earlier RentFlow work; all such changes were left intact.

### Verification completed in this continuation

- `flutter test`: **161/161 passed**.
- `flutter analyze`: **passed**, no issues found.
- `git diff --check`: **passed**.
- Targeted Rules regression using `firebase.contract-termination.emulator.json`:
  `contract_owner_rules_test.js`, `contract_termination_rules_test.js`, and `contract_billing_summary_migration_test.js`: **34/34 passed**.
- Combined invoice/contract/termination/migration Rules run: **50 passed, 8 failed**. The 8 failures are invoice issuance/deletion cases. Firestore reports `maximum of 1000 expressions to evaluate` during multi-document invoice writes (including the seven-detail case). This remains a hard blocker; do not deploy the candidate.
- Candidate SHA-256 after the latest edits: `9b7ab9016d131aa6f0e6a1292ae195844f766d23737204c69ef1cd478eecd29a`.
- The Emulator instance started for the targeted regression shut down cleanly after the run.

### Remaining blockers (do not treat the feature as complete)

1. Refactor invoice Rules/transaction shape to stay below Firestore's expression evaluation limit while preserving exact amount, detail-source, balance and atomicity checks. Re-run the complete relevant Rules regression afterward.
2. Finish final-invoice issuance context. The termination page currently routes to the ordinary invoice wizard with property/room only; it does not pass the active contract, tenant, move-out date or settlement period, so correct final prorating and duplicate prevention are not proven.
3. Keep the migration script emulator-gated for this task. Production baseline verification, backup, dry-run/apply and Rules deployment have not been performed; no Production access or writes were made. Any Production migration or deployment still requires explicit user approval.
4. Termination has Rules coverage but has not been verified end-to-end on the two Simulator UI flows in this continuation.

The files changed for the task remain the list above. The current candidate must not be used for deployment until the expression-limit and final-invoice blockers are resolved and the required regression passes.

## Invoice permission-denied hotfix — 2026-12-24

- Added an explicit `CONTRACT_BILLING_SUMMARIES` rollout define (`false` by default) in `FirebaseEnvironment`.
- With the define off, invoice creation, unpaid-invoice deletion, cash payment and new-contract creation keep the legacy transaction and do not read or write `ContractBillingSummaries`.
- With the define on, those operations require and update the summary atomically. Missing/inaccessible summaries remain errors; there is no permission-denied fallback. Contract termination rejects immediately unless the define is explicitly on, so the unfinished termination flow is unavailable in the Production-compatible default mode.
- This preserves summary/termination code for explicitly configured Emulator work. No Production summary migration has been run. The deployment must keep the define off until Rules and migration are coordinated; after migration the summary-enabled build must be rolled out with Rules that reject legacy writes.

### Hotfix verification

- `flutter analyze`: passed.
- `flutter test`: **161/161 passed**.
- `git diff --check`: passed.
- Both requested Simulator models (iPhone 17 Pro and iPhone 17) are booted.
- Could not directly verify the current Production Rules API in this environment: the installed Firebase CLI has no `firestore:rules:get` command and `gcloud` is unavailable. The exact reported baseline SHA `723c5a...` is not present in the local backup files. No credentials were inspected and no Production API write was attempted.
- A legacy invoice Rules regression against the locally available pre-termination backup (`ac667521...`) was not a valid match for the reported current Production baseline: that older snapshot lacks several current invoice/Manager rule cases and the suite reported 18 failures. Do not use that result to claim Production behavior.
- Candidate Rules remain **50 passed / 8 failed**, with invoice issue/delete transactions exceeding Firestore's 1,000-expression limit. They remain undeployable.
- AppRouter invoice integration against an exact Production Rules snapshot remains unverified because the exact snapshot is unavailable locally and API read access could not be exercised through an available CLI/API tool. The default legacy path is implemented but still needs verification against the actual deployed Rules.

### Hotfix files

- `lib/core/network/firebase_environment.dart`
- `lib/features/bill/data/repositories/firestore_owner_invoice_repository.dart`
- `lib/features/contract/data/repositories/firestore_owner_contract_repository.dart`
- `docs/progress/contract-termination-progress.md`

## Contract termination continuation — 2026-12-24

### Work completed in this continuation

- Added final-settlement context to the existing four-step invoice route: contract, tenant and actual move-out date are passed into the wizard; the wizard defaults to the move-out month and computes rent through the move-out cutoff. It now returns the created invoice ID, and the termination page retains a link to that invoice.
- The termination form persists the explicit no-additional-invoice choice as a null final invoice ID, or stores the linked invoice ID when a final invoice was issued. The repository validates that a linked final invoice belongs to the same Owner and contract and is fully paid before termination.
- Added a rent-calculator regression test for actual move-out proration.
- Fixed the AppRouter termination integration test’s scroll flow. The test previously tried to find a checkbox above the current scroll offset while only dragging toward the bottom. It now finds the refund confirmation checkbox by label, scrolls back to the top for the no-invoice choice, and asserts the loaded Cubit state has no outstanding replacement-contract invoices.
- Tried two safe Rules expression optimizations: shortened the invoice-to-summary reverse link while retaining the summary update’s full ownership/arithmetic validation, and made invoice-notification recipient validation role-conditional. These changes did not clear Firestore’s expression ceiling.

### Verification after the continuation

- `flutter test`: **162/162 passed**.
- `flutter analyze`: **passed**.
- `git diff --check`: **passed**.
- AppRouter Owner termination Emulator integration on the iPhone 17 Pro: **passed** after the test scroll fix. This confirms the tested Owner flow can choose “no additional invoice”, enter deposit settlement, and terminate the replacement contract under the summary-enabled Emulator rules. It is not a full Owner/Tenant two-device termination scenario.
- Contract Owner, termination and migration Rules suites: **34/34 passed**.
- Invoice Rules suite on the same candidate: **18/26 passed; 8 failed**. The failing issue/delete and invoice combinations still exceed the 1,000-expression Rules limit. Do not deploy this candidate.
- Current candidate `firestore.contract-termination.proposed.rules` SHA-256: `c1ebbf0997f607011ce161b5634f63d785b8283eb7f79bdb30ccdfe751cd0b2c`.
- iPhone 17 Pro and iPhone 17 remain booted. The Emulator started for Rules tests was shut down cleanly.

### Remaining blockers

1. Restructure/optimize invoice Rules or transaction schema safely so all invoice issuance and deletion cases remain atomic and pass under the 1,000-expression ceiling. The two local condition simplifications were insufficient; do not weaken validation or treat the 8 failures as acceptable.
2. Complete and test final-invoice behavior when the billing period already has an invoice. The current deterministic room-period invoice ID safely blocks duplicates, but no supplementary final-settlement invoice comparing already billed rent, utilities and services is implemented.
3. Run the full two-device Owner/Tenant termination UI scenario, including tenant notification/history and the post-termination access checks. The current passing integration only exercises Owner UI and Rules/repository behavior.
4. Production Rules API verification and baseline-matching backup were not performed. No Production data was read or written; no Rules deploy or migration was performed. This remains pending explicit approval and complete regression.

Do not report the feature as complete or ready for migration approval until these blockers and all required regressions are resolved.

## Architecture blocker continuation — 2026-12-24 (current session)

### Changes attempted

- Added a staged `DRAFT` invoice issuance path for the summary-enabled candidate: reserve parent, write immutable detail documents, track staged IDs and a running total, then atomically publish the invoice with summary and notifications.
- Added `planned_detail_amounts` and line indices so each detail is checked against its planned amount and source before finalization; the Rules candidate requires the staged IDs and accumulated total to match before a draft can become `UNPAID`.
- Kept the default `CONTRACT_BILLING_SUMMARIES=false` path on the legacy single atomic invoice write and did not include a summary write in that path. This is intended to preserve the deployed data model, but the path has not been validated against a verified current Production Rules snapshot in this session.
- The summary issue transition was changed to a count-only transition; invoice finalization checks that the paired summary points to the same invoice and increments the count. No client operation can decrement the count through the issue transition.

### Verification in this session

- `flutter test`: **162/162 passed**.
- `flutter analyze`: **passed**, no issues found.
- `git diff --check`: **passed**.
- Candidate Rules run with the contract termination emulator config, covering invoice, contract, termination and summary migration: **45/61 passed**. Contract, termination and migration cases passed; **16 invoice cases failed**. The first staged progress update is still rejected by Rules, so a valid invoice cannot complete on the summary-enabled candidate. This candidate is not ready and must not be deployed.
- No two-device termination or supplementary final-invoice integration was completed. The existing wizard still cannot issue a separate additional final invoice for a room/period that already has a standard invoice.
- No Production Rules API access, Production reads/writes, migration or deployment was performed.
- Candidate Rules SHA-256: `60d9cbec4a8355a8c5eee1d85ffd72faf20561d8168f7ca8720eb1edfdf9e627`.
- iPhone 17 Pro and iPhone 17 are booted. Emulator and test processes started for the Rules run have shut down.

### Files changed in this continuation

- `firestore.contract-termination.proposed.rules`
- `lib/features/bill/data/repositories/firestore_owner_invoice_repository.dart`
- `integration_test/invoice_owner_rules_test.js`
- `docs/progress/contract-termination-progress.md`

### Remaining blockers

1. Diagnose why the secure draft progress update is denied; keep the accumulator tied to validated immutable detail amounts. Do not replace it with a status-only or client-trusted total check.
2. Rerun the full 26-case Invoice Rules suite and all 35 Contract/Termination/Migration cases after correcting the candidate.
3. Add the distinct, duplicate-safe supplementary final invoice flow for a period that already has a standard invoice; verify it does not rebill rent or recurring services.
4. Complete Owner/Tenant AppRouter validation on both booted simulators, including settlement and access isolation.
5. Verify the default-off atomic invoice path against an exact trusted Production Rules snapshot before claiming Production compatibility. Do not access or deploy Production as part of this task.

Status remains **BLOCKED**. Summary migration and Rules deployment remain off/pending; no Production migration or writes were run.

## Invoice Rules regression resolution — 2026-12-24

### Root cause and candidate comparison

- The prior checkpoint contained only SHA-256 values for `c1ebbf...` and `60d9cb...`; neither exact Rules file was archived in the workspace, so a literal file-to-file diff between those two hashes is unavailable.
- The reproducible regression in `60d9cb...` was the staged test harness writing Firestore REST values through a helper that encoded them a second time. The resulting fields were maps instead of a list/integer/string; the Emulator surfaced the malformed list access as `map[int]` and routed the malformed final status away from the UNPAID transition. This accounts for the jump in observed failures in that candidate's invoice suite. The 8-failure `c1ebbf...` snapshot is also unavailable, so no unsupported claim about its precise source diff is made.
- After correcting the harness, staged details exposed a genuine Rules issue for meter-rated services: draft `issued_at` is null, while the rate validation fallback compared a timestamp to `issued_at`. The check now uses `issued_at` when set, otherwise the server-created invoice timestamp.

### Implementation now present

- Replaced the staged detail-ID list accumulator with a monotonic staged detail count and staged amount. A detail can only be created at the current count and only with the parent-planned amount; the count advances by one only after that corresponding immutable detail document exists. Finalization requires all planned details and the exact total.
- Kept DRAFT state non-readable by Tenant and non-payable. A draft does not increment the billing summary; finalization still verifies an active contract and is the only invoice transition that increments the summary.
- Bound summary increments in both directions: the Invoice finalization checks the paired summary transition, and a summary increment now checks `getAfter()` for the matching invoice in UNPAID status with matching owner, contract, amount and request-time issue timestamp. A standalone count increment is denied.
- The repository still uses the legacy atomic invoice path when `CONTRACT_BILLING_SUMMARIES` is false. The staged path is only selected when the flag is explicitly enabled.

### Verification

- Minimal DRAFT test: **PASS**. It creates one validated detail, advances the staged count, and confirms Tenant cannot read the DRAFT or its detail and cannot create a cash payment against the DRAFT.
- Invoice Rules: **28/28 PASS**.
- Contract, termination and migration Rules: **35/35 PASS**.
- Combined Rules run: **63/63 PASS** using `firebase.contract-termination.emulator.json` and `demo-rentflow`.
- Flutter: **162/162 PASS**.
- `flutter analyze`: **PASS**, no issues.
- `git diff --check`: **PASS**.
- Current candidate SHA-256: `998b3239ec89d0344cd1d6d82d0f00f529ebea91f3052b52f7820dfef61de8d8`.
- The Emulator does not expose an exact per-request expression counter in these CLI results; the complete target suites pass without expression-limit errors. No separate document-access-call counter was available in the test output.

### Scope and remaining status

- No Production API access, Production reads or writes, migration, Rules deployment, commit or push occurred. `CONTRACT_BILLING_SUMMARIES` remains default-off.
- No supplementary final-settlement invoice was implemented or tested; that remains outside this invoice-Rules-only task.
- No Owner/Tenant two-device termination UI flow was performed in this task.

## Production rollout continuation — 2026-12-25

### Authentication and baseline

- Google Cloud CLI ADC is configured by the user. Firebase Admin SDK read access to project `rentflow-2026` succeeded without displaying credentials.
- Firebase Rules API was read directly. Active Ruleset: `bb41d819-6896-4341-a6c3-d435f5fdf8c8`; SHA-256: `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
- The existing byte-exact Rules backup at `docs/firebase/backups/firestore-production-before-contract-termination-bb41d819-6896-4341-a6c3-d435f5fdf8c8.rules` still matches that SHA.
- Candidate Rules SHA-256: `ae1a20a7a6aeaa5b0064d36a6d9be6a4fbb52987bf4159853a8cc89a4c340541`. An exact copy is saved at `docs/firebase/backups/firestore-contract-termination-candidate-ae1a20a7a6aeaa5b0064d36a6d9be6a4fbb52987bf4159853a8cc89a4c340541.rules`.
- Production and rollback Firebase configs point to the candidate and verified baseline backup respectively.

### Verification

- `flutter test`: **162/162 PASS**.
- `flutter analyze`: **PASS** after fixing one unnecessary interpolation-braces lint in `integration_test/owner_invoice_firestore_emulator_test.dart`.
- `git diff --check`: **PASS**.
- Candidate Invoice + Contract + Termination + Migration Rules suites: **65/65 PASS** (including the Tenant DRAFT-list restriction).
- Owner invoice AppRouter integration on iPhone 17 Pro with `CONTRACT_BILLING_SUMMARIES=true`: **PASS**. It exercised ordinary and final-settlement issuance, including a period with no source invoice, rent, confirmed utility readings, and recurring service; the Tenant SDK could read the issued invoice.
- Tenant invoice AppRouter integration on iPhone 17: **PASS** (2 executed, 2 skipped by the test suite’s existing flags); the Tenant could read the Owner-issued invoice.
- Contract AppRouter integration on iPhone 17 Pro: **PASS** (1 test).
- Both iPhone simulators remain booted.

### Production migration gate — BLOCKED

- Admin SDK dry-run by contract reports **4/4 valid**, 2 invoices, zero outstanding and zero unpaid invoices.
- A broader read-only backup/audit of `Contracts`, `Invoices`, `PaymentTransactions`, `ContractBillingSummaries`, and `ContractBillingMigrationLocks` found **one orphan PaymentTransaction** among 3 payment documents: it has no contract ID, points to a missing invoice, and lacks a valid payment method and confirmer. The other two payment records are linked. No document identifiers or values are included here.
- This orphan was not seen by the per-contract migration dry-run because it has no `contract_id` and therefore is not returned by any contract-scoped payment query. The whole-dataset audit is the authoritative safety finding. Historical intent cannot be inferred safely, so migration and Rules deployment are stopped. No Production data was modified and no Rules were deployed.
- A protected pre-migration data snapshot is saved at `docs/firebase/backups/contract-billing-data-before-migration-2026-12-25.json` (mode `0600`, SHA-256 `67ba2f84b13c84418c960c45b8cedacb9800510daefd28e7ef29cd6ec23484a2`). It contains 4 Contracts, 2 Invoices, 3 PaymentTransactions, 0 summaries, and 0 migration locks.
- Do not delete, reassign, or otherwise “repair” the orphan payment without a separately verified business decision. After the historical payment is reconciled, rerun the full dry-run, create a fresh backup, rerun required regression, then follow the existing candidate-first, fail-closed migration rollout and verify Rules API after deployment.
- Rollback Rules config remains `firebase.contract-termination.rollback.production.json`. If migration is later applied, use the guarded migration rollback only before any post-migration billing operation; do not roll Rules back independently while summaries exist, because legacy clients could then write without updating summaries.

Current status: **BLOCKED — Production migration/deploy not performed due to inconsistent historical payment data.**

## Orphan PaymentTransaction investigation — 2026-12-25

- Read-only Admin SDK inspection identified `PaymentTransactions/SEED_TRANSACTION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001`.
- Business fields: `transaction_id` matches the document ID; `invoice_id` is `SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001`; `contract_id` is absent; `amount` is **3,200,000 VND**; `transaction_status` is `SUCCESS`; `payment_method` is `BANK_TRANSFER`; `created_at`, `confirmed_at`, and `paid_at` are all `2026-11-17T16:09:18.926Z`; `updated_at` and `confirmed_by` are absent. `reference_code` and all owner/tenant/property identifiers are redacted in the report.
- Relationship audit: the referenced Invoice and the documented seed Contract no longer exist; there are **0** InvoiceDetails for the invoice; there is no ContractBillingSummary for the seed contract. A seed `Notifications/{...}` document of type `INVOICE` and **1** NotificationRecipient still exist, so the old sample notification can remain visible and point to a missing invoice.
- Revenue source review: the current Revenue feature reads invoice data, not PaymentTransactions directly. This orphan is not linked to either existing Invoice or the contracts considered by the migration, so it is not included in current invoice balance/revenue calculations. Its standalone `SUCCESS` marker is still financially ambiguous and is why migration preflight must not ignore it.
- Source search across current source, mocks, seed and migration scripts, Firebase setup files, and Git history found this exact ID only in `docs/firebase/FIRESTORE_SCHEMA_AUDIT.md` (appendix rows 468, 470–472). The audit was committed on 2026-12-02 (`d8abbee`) and lists the Invoice, notification, recipient and payment as `SEED_*` documents. No executable seed creator or exact creation record was found. This is strong evidence that it is development/sample data, but it does not prove who created it or rule out a real transfer reference.
- A separate raw backup was created at `docs/firebase/backups/payment-transaction-SEED_TRANSACTION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001-before-resolution.json`, mode `0600`, SHA-256 `2ec657df72bc230722076178b8edb2bd0c869c7827937a97359c1d3122c69b69`. The full pre-migration snapshot also contains it.
- **No Production document was deleted or modified.** Proposed action, pending explicit confirmation: delete only the backed-up PaymentTransactions document above. This will not remove the existing notification/recipient; that separate stale notification can be reviewed afterward. Re-run the global audit and dry-run before migration.

### Tenant skipped-test and shared invoice verification

- `invoice remains readable when legacy Rules deny payment history` is guarded by `LEGACY_PAYMENT_RULES`; it targets legacy Rules behavior and is intentionally not enabled for the current candidate Rules run.
- `Tenant Simulator reads the exact invoice issued by the Owner Simulator` is guarded by `BILLING_SHARED_INVOICE`. It was rerun with `BILLING_SHARED_INVOICE=true` in one Emulator session after the Owner AppRouter test seeded the invoice. Owner test: **1/1 PASS**. Tenant suite: **3 PASS, 1 skipped** (only the legacy-Rules-only case).
- The Owner AppRouter integration explicitly creates a `FINAL_SETTLEMENT` invoice with no source invoice (`final_settlement_prior_invoice_id == null`), adds confirmed utility readings and a recurring service, verifies invoice details were stored, and verifies Tenant access. The branch passed. The supplemental final-invoice branch had also passed in the same Owner integration.
- Emulator Rules migration/rollout remains covered by the current **65/65** Invoice, Contract, Termination and Migration Rules run. Production rollout remains blocked on the unresolved sample payment; no migration/deploy was performed.

## Authorized seed cleanup and rollout attempt — 2026-12-25

- Revalidated Production Rules baseline and exact backup before any write. Both remained Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256 `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
- Verified `Notifications/SEED_NOTIFICATION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001` is `INVOICE`, points via `related_entity_type/related_entity_id` to the absent seed invoice, and has exactly one recipient whose `notification_id` matches. Confirmed the seed Invoice, Contract, and InvoiceDetails are absent.
- Backed up notification and recipient at `docs/firebase/backups/orphan-invoice-notification-SEED_NOTIFICATION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001-before-resolution.json`, mode `0600`, SHA-256 `39f4ea07e68a291ec58e3b538943db8dc83ff7fb538e5e8c8c1795f2d9224793`.
- Under the user’s explicit authorization, atomically deleted only the specified sample PaymentTransaction, the verified seed notification, and its sole matching recipient. Post-delete reads confirmed all three are absent. No other Production documents were changed.
- Full post-cleanup audit: **4 Contracts, 2 Invoices, 2 PaymentTransactions, 0 ContractBillingSummaries, 0 migration locks, 0 orphan invoices, 0 orphan payments**. Dry-run: **4/4 valid**, 2 invoices, 0 outstanding, 0 unpaid.
- Refreshed pre-migration data backup: `docs/firebase/backups/contract-billing-data-after-seed-cleanup-before-migration-2026-12-25.json`, mode `0600`, SHA-256 `9c2d3f823c15e55914af6c61142d59692305f7ae8538da71239a7e8b7db5a64c`.
- Re-ran candidate Rules suites: **65/65 PASS**. Candidate file and its exact backup remain SHA-256 `ae1a20a7a6aeaa5b0064d36a6d9be6a4fbb52987bf4159853a8cc89a4c340541`.
- Firebase CLI dry-run compiled the candidate. Its actual deploy failed with HTTP 409 because the `cloud.firestore` Release already exists. Rules API confirmed the active Release was not changed. CLI had created candidate Ruleset `projects/rentflow-2026/rulesets/07ebff44-e4e8-4566-8bdd-d0415382eaa1`, whose SHA matches the tested candidate, but it remains inactive.
- Official Rules API PATCH of the active Release was then attempted only after verifying baseline and candidate hashes. The API rejected it: compiled executable size **302,470 bytes**, above the **256,000-byte** maximum. Active Release was re-read afterward and still points to baseline Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA `723c5a...1672c`; summaries and migration locks remain **0**.
- Do not run migration or enable `CONTRACT_BILLING_SUMMARIES` until a security-preserving, deployable Rules candidate passes all required emulator regressions and its compiled executable is below the API limit. Do not drop Rules checks just to shrink the candidate. Candidate-first fail-closed rollout remains the intended order once that blocker is resolved.

Current status: **BLOCKED — seed cleanup and dry-run completed; Production migration and Rules activation were not performed because Rules API rejected the tested candidate for executable size.**
- Both iPhone 17 Pro and iPhone 17 were confirmed booted after tests.
- The Invoice Rules candidate and its related Rule regressions are ready for continued Emulator work; this is not approval to migrate or deploy the contract-termination candidate.

## Final settlement invoice continuation — 2026-12-24

### Candidate preservation

- Before source changes, verified `firestore.contract-termination.proposed.rules` SHA-256 as `998b3239ec89d0344cd1d6d82d0f00f529ebea91f3052b52f7820dfef61de8d8`.
- Saved an exact byte-for-byte copy at `docs/firebase/backups/firestore.contract-termination.proposed.rules.998b3239ec89d0344cd1d6d82d0f00f529ebea91f3052b52f7820dfef61de8d8.bak`; its SHA-256 matches the source. The Rules candidate was not modified.

### Work completed

- The termination screen now retains and displays all issued invoices for the contract, not only invoices with a remaining balance.
- An issued invoice marked with the existing final-settlement contract/date snapshots is recognized when reopening termination. Its total, amount paid, remaining balance and current payment status are displayed, and its existing details route is available.
- The Owner termination submit path reuses that recognized final invoice ID after a page reload instead of depending only on an in-memory route result.
- The two requested choices remain visible when no final invoice exists: `Tạo hóa đơn tất toán` and `Không tạo hóa đơn`.

### Verification

- `flutter test`: **162/162 PASS**.
- `flutter analyze`: **PASS**.
- `git diff --check`: **PASS**.
- Invoice + Contract + Termination + Migration Rules Emulator suites: **63/63 PASS**, using both Auth and Firestore emulators with `firebase.contract-termination.emulator.json` and `demo-rentflow`.
- An initial Rules command started only Firestore; three suites correctly refused to run without Auth. Re-running with `--only firestore,auth` passed all 63 tests.
- iPhone 17 Pro and iPhone 17 are booted.

### Remaining blocker — final invoice is not complete

- The normal settlement path for a period without an existing invoice still uses the existing final-settlement fields in the four-step wizard. This continuation did not complete a new issue-through-UI test for that path.
- A supplemental settlement invoice for a period that already has an invoice is **not implemented**. The current repository checks all invoices for the room/period and rejects creation; its invoice ID is the periodic room/period ID. Rules `validInvoiceParent` also requires that deterministic ID and the first rent detail `${invoiceId}_0`, and the current meter reading ID is immutable/deterministic by room-period-type. A safe supplement needs a distinct contract-scoped invoice identity, explicit link to the prior invoice, detail snapshots proving unbilled rent/service/utility amounts, a final meter snapshot/audit source, matching DRAFT/finalization Rules, and deletion/recreation handling. No shortcut or fallback was added.
- Partial rent/service coverage has no implemented calculation against prior invoice detail snapshots. It must not be guessed. No supplementary settlement, end-to-end settlement invoice issuance, settlement payment, or two-device settlement scenario was tested in this continuation.
- No Rules, Production data, migration, or deployment were changed/performed. `CONTRACT_BILLING_SUMMARIES` remains default-off for Production.

### Files changed in this continuation

- `lib/features/contract/presentation/bloc/contract_termination_cubit.dart`
- `lib/features/contract/presentation/pages/contract_termination_page.dart`
- `lib/features/bill/domain/entities/owner_invoice.dart`
- `lib/features/bill/data/repositories/firestore_owner_invoice_repository.dart` (maps the existing final-settlement snapshots to the Owner invoice entity)
- `docs/firebase/backups/firestore.contract-termination.proposed.rules.998b3239ec89d0344cd1d6d82d0f00f529ebea91f3052b52f7820dfef61de8d8.bak`

Status: **NOT COMPLETE**. Continue by implementing and testing the separately identified, Rules-protected supplemental settlement invoice path; do not deploy or migrate Production until its security and regression suites pass.

## Final settlement invoice continuation — draft staging and integration regression (2026-12-24)

### Changes in this continuation

- Draft invoice detail creation now occurs atomically with its staged count/amount update. The repository no longer tries to read a not-yet-created `InvoiceDetails` document, which Rules correctly deny.
- The Rules draft-progress check now uses `existsAfter()` to validate details created in the same atomic write.
- Concurrent requests for the same deterministic invoice draft now resume only when the actor, identity, total, detail IDs, amounts, and staged prefix all match. Otherwise the operation remains denied; no `permission-denied` fallback to the legacy path was added.
- Prior rent coverage is validated against its immutable rent line snapshot and date interval before the final invoice omits rent.
- Fixed two navigation generic mismatches: the room and Owner invoice list now expect the `String` invoice ID returned by the creation route. Updated the focused route test accordingly.

### Verification

- Flutter: **162/162 PASS** (`flutter test`; `/tmp/rentflow-final-settlement-flutter-final.log`).
- `flutter analyze`: **PASS**, no issues.
- `git diff --check`: **PASS**.
- Combined Invoice, Contract, Termination, and Migration Rules regression: **64/64 PASS**, using `firebase.contract-termination.emulator.json`, Auth + Firestore emulators, project `demo-rentflow`.
- Owner invoice AppRouter integration on iPhone 17 Pro with Auth/Firestore Emulator and `CONTRACT_BILLING_SUMMARIES=true`: **PASS**. This validates standard invoice issue/payment and concurrent duplicate handling; it does not validate final settlement issuance.
- Both iPhone 17 Pro and iPhone 17 remain booted.

### Candidate preservation

- Current candidate SHA-256: `40985f3335ffc48b89a5667368573d58f2218b9e5e099fede9601b9eb27a7020`.
- Exact candidate backup: `docs/firebase/backups/firestore.contract-termination.proposed.rules.40985f3335ffc48b89a5667368573d58f2218b9e5e099fede9601b9eb27a7020.bak`; backup SHA-256 matches the candidate.
- This differs from the starting candidate `998b3239...` because Rules were changed in this continuation to validate same-commit detail creation and prior rent coverage. No Production Rules were read or deployed.

### Remaining work and status

- **M-B is incomplete.** A prior invoice covering rent in full is recognized and rent is omitted. Partial rent coverage is conservatively rejected; the remaining amount is not calculated from multiple verified snapshots.
- Final meter readings are not yet stored in a separate contract-linked settlement snapshot. If a prior invoice already contains electricity/water for the period, this repository still refuses to add that utility charge rather than risk rebilling it. The required 200 → 250 kWh supplemental example is not implemented.
- Service lines already present in a prior invoice are rejected from the final invoice; no complete partial-service reconciliation exists. Manual surcharge/discount handling remains available through existing invoice request data, but a full settlement wizard path with accurate prior-period reconciliation has not been verified.
- No real supplemental final invoice was issued through AppRouter/Firestore Emulator. No settlement payment or atomic issuance-versus-termination scenario was tested. Therefore this work is **NOT FINAL SETTLEMENT INVOICE READY**.
- No Production access, data writes, migration, Rules deployment, commit, or push occurred. `CONTRACT_BILLING_SUMMARIES` remains default-off outside the explicit Emulator integration.

## Billing reconciliation continuation — Group A attempt (2026-12-24)

### Group A result: partial rent reconciliation remains blocked

- A candidate implementation was explored for a prior `ACTUAL_DAYS` rent snapshot followed contiguously by an unbilled final-settlement interval.
- The first Rules variant exceeded Firestore's 1,000-expression evaluation limit in the existing full-coverage final-settlement issuance test. A reduced variant compiled and restored that existing test, but the new partial-rent issuance fixture was still denied by `validInvoiceParent`; the exact failing predicate was not isolated. No unverified source was allowed to issue.
- The attempted Rules and test changes were discarded. The candidate is restored byte-for-byte to SHA-256 `40985f3335ffc48b89a5667368573d58f2218b9e5e099fede9601b9eb27a7020`, matching the preserved backup at `docs/firebase/backups/firestore.contract-termination.proposed.rules.40985f3335ffc48b89a5667368573d58f2218b9e5e099fede9601b9eb27a7020.bak`.
- No partial-rent implementation is considered complete. The existing behavior still safely rejects a previous rent snapshot that does not cover the entire final settlement interval.

### Verification after restoring the candidate

- Existing combined Rules baseline: **64/64 PASS** using `firebase.contract-termination.emulator.json` with Auth + Firestore and `demo-rentflow`.
- Flutter suite remains **162/162 PASS** from the preceding full run. No lasting Flutter source/test changes were introduced by this Group A attempt.
- `flutter analyze`: **PASS**. `git diff --check`: **PASS**.
- Both iPhone simulators remain booted.

### Remaining reconciliation scope

- Group A partial rent: incomplete; must first reduce Rules expression cost and isolate the denied predicate with a minimal fixture.
- Group B final utility snapshots: not implemented. There is no contract-linked final meter snapshot and no verified 200 → 250 kWh / 190,000đ supplemental path.
- Group C service reconciliation: not implemented beyond existing duplicate-service rejection; partial recurring services and previously billed one-off exclusions are not fully reconciled.
- Groups D/E: no real supplemental issuance/payment/summary UI integration and no issuance-versus-termination concurrency test were completed.
- No migration, Production access/write, deployment, commit, or push occurred.

Status remains **NOT FINAL SETTLEMENT INVOICE READY**. The existing 64/64 Rules baseline is preserved; it does not prove billing reconciliation is complete.

## Final settlement invoice implementation — milestone A (2026-12-24)

- Added an explicit `invoice_type` (`REGULAR` / `FINAL_SETTLEMENT`) to new invoice drafts; legacy invoices with no field are interpreted as `REGULAR` by the Rules and domain model.
- Kept the existing periodic room/month invoice ID. Final settlement uses the contract-scoped ID `${roomId}_FINAL_${contractId}`.
- Rules now bind a final invoice to its room, contract, tenant, Owner, move-out date and deterministic ID. Final invoices may omit the rent line; regular invoices still require the deterministic rent detail.
- Added a Rules regression proving a final invoice without rent reaches `UNPAID`, Tenant can read the issued invoice, a second issue under the same contract ID is denied, and a regular invoice without rent is denied.
- Invoice Rules: **29/29 PASS** on `firebase.contract-termination.emulator.json` / `demo-rentflow`.
- Candidate Rules SHA-256 after milestone A: recorded in the matching file under `docs/firebase/backups/`.
- No Production access, migration, writes, deployment, commit or push.

### Milestone B status

- The repository still rejects a final invoice whenever any invoice exists in the billing period; this must be narrowed so a regular invoice and the contract-scoped final invoice can coexist while duplicate final issuance remains impossible.
- Existing code currently adds full-period rent and has no verified comparison of prior invoice line snapshots or separate final meter snapshot. Do not treat the feature as complete. The next implementation must only omit/reduce a charge when immutable prior invoice details prove the amount/coverage; ambiguous legacy invoice data must be rejected rather than guessed.

## Simplified final-settlement supplement — 2026-12-25

### Implemented scope

- Kept the existing four-step invoice wizard and the two settlement choices. A period with no issued invoice continues through the regular final-settlement path.
- When a regular invoice already exists, the Owner can open a supplemental `FINAL_SETTLEMENT` draft linked to the selected source invoice. The wizard explains that rent, utilities, and recurring services are not copied from the source invoice. It accepts only manually entered one-time charges and discounts for this path; the Owner must explicitly confirm that the source was reviewed and charges are not duplicated.
- The source relationship, creator, creation/issue timestamps, and charge snapshots are retained. The source invoice is not modified. The deterministic contract-scoped settlement identity prevents a second final settlement for the same contract.
- The supplemental path is Owner-only. A Manager cannot issue a final settlement. Drafts remain hidden from Tenant and cannot be paid; issue uses the existing summary-aware transaction path. The termination screen retains outstanding balances as a blocker until the existing payment workflow settles them.
- The candidate Rules hash is `a2d285f91d52e62023b5ee375eede4479bdccd5b39a2671352ed1dce7e3bb8ba`. An exact copy is stored at `docs/firebase/backups/firestore.contract-termination.proposed.rules.a2d285f91d52e62023b5ee375eede4479bdccd5b39a2671352ed1dce7e3bb8ba.bak`; both files were SHA-256 verified. The previously recorded `40985f...` candidate remains preserved separately and is not the current candidate.

### Verification

- Rules suites: **65/65 PASS** (the 64-test checkpoint baseline plus a Manager final-settlement denial test), using Auth and Firestore Emulator with `firebase.contract-termination.emulator.json` / `demo-rentflow`.
- Flutter tests: **162/162 PASS** (`flutter test --concurrency=1 --reporter expanded`).
- `flutter analyze`: **PASS**; `git diff --check`: **PASS**.
- Owner AppRouter integration on iPhone 17 Pro with Auth/Firestore Emulator and `CONTRACT_BILLING_SUMMARIES=true`: **PASS**. It issued a supplemental invoice with a manual one-time charge linked to the source, verified the shared invoice and Tenant notification path, paid it using the existing cash workflow, and verified the summary cleared the outstanding count without changing the source invoice.
- Tenant invoice AppRouter integration on iPhone 17 with the same Emulator configuration: **PASS**. It verified Tenant invoice loading (including the exact invoice issued by the Owner Simulator), notification/list behavior, and the existing payment-history visibility scenarios.
- Both iPhone 17 Pro and iPhone 17 remain booted. No Production access, write, migration, Rules deployment, commit, or push occurred. `CONTRACT_BILLING_SUMMARIES` remains off by default; it was enabled only in the Emulator integration command.

### Deliberate limitation

The supplemental path is a manual Owner adjustment. The system does not automatically reconcile partially billed rent, utility consumption, or recurring service coverage, and it does not prove that a manually entered amount is economically correct. The source invoice is visible and linked, and the Owner confirmation is required, but the Owner is responsible for verifying the amount and avoiding duplicate charges. If reliable historical coverage is needed, that is separate work and must not be inferred from this path.

### Current status

The simplified supplemental invoice path has been issued, paid, and checked against summary behavior on Emulator, with Rules and Flutter regression passing. Production remains unchanged. Contract termination itself still must not be considered production-ready solely from this milestone; no Production migration or deployment was performed.

## Auto-finalize/deploy verification — 2026-12-25

### Final checks completed

- Re-read the active Ruleset through the Firebase Rules API for `rentflow-2026`: Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256 `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
- The byte-for-byte Production Rules backup at `docs/firebase/backups/firestore-production-before-contract-termination-bb41d819-6896-4341-a6c3-d435f5fdf8c8.rules` matches that SHA-256.
- The current candidate `firestore.contract-termination.proposed.rules` is SHA-256 `a2d285f91d52e62023b5ee375eede4479bdccd5b39a2671352ed1dce7e3bb8ba`; its exact `.bak` copy also matches.
- Corrected the Production config to point at the candidate and the rollback config to point at the verified Production backup. Both JSON files resolve to existing files and their hashes were checked. No deploy was performed.
- Read-only Production migration dry-run using the migration's `buildSummary` validation: 4 contracts inspected, 4 valid, 0 blocked/inconsistent. The dry-run observed 2 invoices, 3 payment transactions, and no existing summaries; it made no writes.
- Re-ran the full Flutter suite: **162/162 PASS**.
- Re-ran Invoice + Contract + Termination + migration Rules on Auth/Firestore Emulator: **65/65 PASS**.
- `flutter analyze`: **PASS**. `git diff --check`: **PASS**.
- Existing Owner invoice AppRouter integration issued and paid the manual supplemental final-settlement invoice and verified the Tenant-visible invoice/notification and summary. Existing contract integration checked unpaid-balance blocking and the no-additional-invoice termination/release/replacement path. Both iPhone 17 Pro and iPhone 17 remain booted; no Emulator/test process remains active.

### Why Production migration/deploy did not proceed

- The migration script uses `firebase-admin` transactions. The authorized Firebase CLI identity can read Rules/Firestore and has the relevant IAM permissions, but this runtime has no Application Default Credentials. The Admin SDK rejected a CLI-token credential adapter. A transactional Firestore REST migration driver has not been implemented and tested against Emulator, so no Production summary writes or data backup were attempted. The existing script's `--allow-production` flag does not by itself make CLI credentials usable by Admin SDK.
- A full direct AppRouter test for issuing a **non-supplemental** final-settlement invoice when no regular invoice exists was not run. The supplemental issuance path passed, but that does not prove the separate no-source path.
- Production client rollout is not yet coordinated: `CONTRACT_BILLING_SUMMARIES` defaults to `false`. Deploying the candidate before a tested migration and an enabled client build would make old/default clients fail closed on summary-protected billing operations. No atomic rollout mechanism was verified in this task.

### Outcome

No Production documents were written or changed, no summary migration ran, and no Rules deployment occurred. This task is **BLOCKED** pending a tested authenticated migration execution path and direct no-source final-invoice integration coverage, followed by a coordinated client/rules rollout. Do not treat candidate Emulator PASS or dry-run validity as Production readiness.

## Firestore Rules executable-size optimization — 2026-12-25

### Candidate and measured size

- Continued from the over-limit candidate and preserved each successful candidate snapshot. The current candidate is `firestore.contract-termination.proposed.rules`, SHA-256 `80e6862dbd25c721dc9247ee4150288719fb0cb0fae294f8e4c984913c18ca37`. An exact backup is `docs/firebase/backups/firestore.contract-termination.proposed.rules.80e6862dbd25c721dc9247ee4150288719fb0cb0fae294f8e4c984913c18ca37.rules`; both hashes match.
- Measured compiled executable size with the official Firebase Rules API by creating an inactive Ruleset and attempting to create a uniquely named, non-production probe Release. The API rejected it at **287,179 bytes** against the **256,000-byte** maximum. No active Release was changed. The temporary inactive probe Rulesets created during this measurement were deleted afterward.
- The prior candidate in this optimization run measured **302,470 bytes**. Validated reductions total **15,291 bytes** (about 5.1%), but the current candidate remains **31,179 bytes over** the limit. The preferred 230,000-byte target remains 57,179 bytes away.

### Optimizations and validation

- Removed provably duplicated exact-key checks, retaining key-count and required-key checks; cached repeated Manager/utility reads; replaced staged invoice progress branch expansion with bounded indexed lookup; replaced pairwise detail-ID uniqueness comparisons with set-size validation; removed parent/finalization checks already enforced by immutable DRAFT creation/progress rules; removed repeated verification and Manager assignment checks where the delegated helper already enforces them.
- A final-settlement payment check now reads the referenced invoice once in a scoped helper instead of repeating the path/get expression. This preserved behavior and reduced the measured executable from 287,865 to 287,179 bytes.
- Ran the candidate’s Invoice, Contract, Termination, and Billing Summary Migration Rules suites with Auth + Firestore Emulator: **65/65 PASS**, including bounds, denied access, race, payment, and summary cases.
- Ran Flutter suite: **162/162 PASS**. `flutter analyze`: **PASS**. `git diff --check`: **PASS**.
- Both iPhone 17 Pro and iPhone 17 remain booted. Previously completed Owner/Manager/Tenant and contract-related AppRouter integrations remain the latest UI integration evidence; no app code was changed in this size-optimization segment.

### Deployment and migration status

- **No Production migration or Rules deployment was performed.** The active Production baseline remains the previously verified Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256 `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`; its byte-exact backup remains `docs/firebase/backups/firestore-production-before-contract-termination-bb41d819-6896-4341-a6c3-d435f5fdf8c8.rules`.
- The API compile-size rejection is a deployment blocker. Do not migrate or enable `CONTRACT_BILLING_SUMMARIES` until a behavior-preserving candidate is below the executable limit and required regressions pass. Production currently remains on its existing rules; the candidate’s 65/65 Emulator result does not change that status.
- The dominant constraint is that the verified Production baseline was already approximately 255,927 compiled bytes, leaving roughly 73 bytes of headroom; the additional Manager, invoice-integrity, billing-summary, and termination predicates exceed the executable budget. Local helper consolidation alone does not materially reduce compiled size. A larger, security-preserving reduction to existing production Rules or an equivalent smaller Rules architecture is still required; do not shift these checks to Flutter or weaken access controls.

Status remains **BLOCKED — NOT DEPLOYED** due to compiled Rules executable size. No Production documents were changed, no migration ran, no release was activated, and no commit/push occurred.

## Emulator demo preparation — 2026-12-25

### Scope decision

- Stopped Rules optimization as requested. No Rules candidate or backup was edited or removed.
- `CONTRACT_BILLING_SUMMARIES` remains explicitly default-off in `lib/core/network/firebase_environment.dart`; only Emulator commands opt in with `--dart-define=CONTRACT_BILLING_SUMMARIES=true`.
- No Production migration, document write, Rules deploy, app configuration rollout, commit, or push was performed. Production remains on Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256 `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`. Its compiled executable was previously measured at 255,927/256,000 bytes. The matching byte-exact backup remains present.
- The Rules candidate remains `firestore.contract-termination.proposed.rules`, SHA-256 `80e6862dbd25c721dc9247ee4150288719fb0cb0fae294f8e4c984913c18ca37` (287,179 compiled bytes; over Firebase’s limit). Its exact backup remains at `docs/firebase/backups/firestore.contract-termination.proposed.rules.80e6862dbd25c721dc9247ee4150288719fb0cb0fae294f8e4c984913c18ca37.rules` and was hash-checked.

### Reusable Emulator data and guide

- Added `scripts/seed_contract_termination_emulator_demo.js`. It requires `GCLOUD_PROJECT=demo-rentflow` plus Auth and Firestore emulator host variables, and refuses to run otherwise. It idempotently provisions demo Owner/Tenant accounts and three active contracts: D01 without invoices, D02 with one unpaid invoice, and D03 with a paid source invoice. Re-running restores the fixtures; it does not clear unrelated Emulator data.
- Added `docs/testing/contract-termination-emulator-demo.md` with start, seed, two-device launch, integration commands, fixture details, demo sign-ins, and explicit Production boundary.
- The seed script was run successfully against Auth/Firestore Emulator. `node --check` passed.

### Simulator verification

- Owner AppRouter contract integration on iPhone 17 Pro, with Auth/Firestore Emulator and `CONTRACT_BILLING_SUMMARIES=true`: **1/1 PASS**. It exercised the Owner contract flow including termination/release behavior.
- Tenant invoice AppRouter integration on iPhone 17 with the same emulator settings: **2 passed, 2 skipped by existing suite conditions**. It verified Tenant reads the Owner Simulator’s invoice from the shared Emulator.
- Targeted Tenant Linking/contract AppRouter integration on iPhone 17: **1/1 PASS**. It rendered linked active and ended contracts, showed the ended status, and opened contract detail.
- `flutter analyze`: **PASS**; `git diff --check`: **PASS**.
- Both iPhone 17 Pro and iPhone 17 are booted. Auth and Firestore Emulator remain running for demo at ports 9199 and 8099.
- This is not a paired live-session test proving that the exact contract just terminated on the Owner device immediately appeared in the Tenant contract list. The guide states this limit; use the two app commands for that manual demonstration.

### Status

Contract termination status for the đồ án: **IMPLEMENTED — EMULATOR VERIFIED — PRODUCTION DEFERRED**. Existing Production features were not changed by this work; this turn did not run a broad live-Production smoke test. Production termination remains unavailable until a candidate fits the Rules executable limit and a safe coordinated rollout is approved after the đồ án.

## Owner termination button and two-device demo launch — 2026-12-25

- The Owner detail button was wired to `Navigator.pushNamed<bool>(AppRoutes.contractTermination, arguments: contract.contractId)`. `AppRouter` creates the termination Cubit/Page for that route. The button is rendered only when `canTerminate` is true and the contract is not ended; Manager detail passes `canTerminate: false`.
- Before this launch there was no active Runner process on either simulator. The app source compiles `CONTRACT_BILLING_SUMMARIES` with default `false`; the repository intentionally refuses termination when it is false. Added an explanatory SnackBar at the button tap for non-Emulator/default-off builds instead of silently attempting an unavailable Production flow. In an Emulator build with both Emulator and summary defines true, the existing route is unchanged.
- Started Owner app on iPhone 17 Pro and Tenant app on iPhone 17 with Auth/Firestore Emulator host `127.0.0.1`, ports 9199/8099, `CONTRACT_ROOM_LOCKS=true` and `CONTRACT_BILLING_SUMMARIES=true`. Both `flutter run` sessions remain attached and the apps are open. The `demo-rentflow` Auth/Firestore Emulator remains active.
- Emulator demo accounts: Owner `demo-termination-owner@example.invalid`; Tenant `demo-termination-tenant@example.invalid`; password for both `Demo-only-RentFlow-42!`. The seed script was rerun against the Emulator immediately before launch.
- `flutter analyze`: PASS; `git diff --check`: PASS. No Rules, Production config, candidate, backup or data changed.

## VS Code Emulator launch-profile correction — 2026-12-25

- Follow-up screenshot showed the Production-disabled SnackBar. The active VS Code launch profile was `RentFlow (Production, Contract Locks)` and passed only `CONTRACT_ROOM_LOCKS=true`; it omitted both `FIREBASE_EMULATORS=true` and `CONTRACT_BILLING_SUMMARIES=true`. This is why that app build took the Production-disabled branch. The prior terminal-launched Emulator builds had exited, while VS Code had launched its default profile.
- Added `RentFlow (Emulator, Contract Termination Demo)` to `.vscode/launch.json` with the demo project host/ports and all required contract/summary defines. Kept the Production profile unchanged.
- Reinstalled/relaunched Owner on iPhone 17 Pro and Tenant on iPhone 17 using the explicit Emulator defines and `--no-resident`; the emulator process remains running. The apps are open and the same demo credentials/fixture set apply.
- `flutter analyze` and `git diff --check` were passing immediately before this launch-profile-only change; final JSON and whitespace checks are recorded with the task result.
- After the screenshot persisted, moved the Emulator demo profile to the first Run/Debug entry and explicitly reinstalled both Simulator apps again with the full Emulator defines. VS Code can retain an old selected launch profile, so the demo profile should still be explicitly selected from the dropdown if VS Code shows the Production profile.

## Product-scope review: Production vs. termination candidate — 2026-12-25

### Fresh Production comparison

- Read the active `cloud.firestore` Release and referenced Ruleset directly through the Firebase Rules API. Production is still Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256 `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
- Production `getExecutable` decodes to **255,927 bytes**. The candidate is **287,179 bytes**, a net increase of **31,252 bytes**. Production had 73 bytes below the 256,000-byte ceiling, so there is effectively no capacity to add a second multi-document lifecycle using the current production Rules shape.
- Source-level top-level comparison (source bytes are not executable bytes) shows the largest expanded groups: Invoices +18,409; Notifications +13,612; InvoiceDetails +12,328; Contracts +7,521; ContractBillingSummaries +7,299; UtilityReadings +5,557; Services +4,113; ManagerNotificationReads +4,037; ContractBillingMigrationLocks +3,374; PaymentTransactions +2,977. The candidate also reduces existing UtilityReadingLocks by 43,557 source bytes and MaintenanceRequests by 7,962, confirming this is not merely unoptimized formatting or comments.

### Compiler-backed group probes

These are **diagnostic-only inactive probes** made by substituting Production match blocks into a candidate copy; they were not tested or activated and are not deployment proposals. Their purpose was to attribute executable cost without changing the working candidate:

- Removing the candidate ContractBillingSummaries and ContractBillingMigrationLocks match blocks measured **271,575 bytes** (15,604 bytes less), still over the ceiling.
- Replacing candidate Notifications and ManagerNotificationReads with Production blocks measured **261,998 bytes** (25,181 bytes less), still over the ceiling.
- Replacing candidate Contracts and ContractRoomLocks with Production blocks measured **273,839 bytes** (13,340 bytes less), still over the ceiling.
- Replacing Invoice, InvoiceDetails, and PaymentTransactions with Production blocks allowed the API to create an inactive probe Release (therefore below the ceiling), but did not produce an exact byte count in the API error path. This diagnostic replacement removes the candidate's newer invoice/payment integrity rules and is not safe to deploy as a substitute.
- Savings are non-additive because Firestore compiles cross-scope helper calls and transaction predicates together. No one group is a safe single-file switch that solves the limit. In particular, deleting only the summary rules is not a valid fix: issue/payment/delete and termination would no longer have a Rules-protected atomic balance source, and old clients could bypass that state.

### Decision and safe product scope

- Kept the exact candidate unchanged at SHA-256 `80e6862dbd25c721dc9247ee4150288719fb0cb0fae294f8e4c984913c18ca37`; it remains backed up byte-for-byte.
- No production-safe simplification found in this pass can recover the required 31,179 bytes while preserving invoice issuance/payment integrity, Tenant notification access, Manager scopes, and termination's unpaid-invoice/race protections. The diagnostic variants that fit remove invoice/payment protections, so they are explicitly rejected.
- The safe near-term scope for the đồ án is to retain and demonstrate the completed Owner/Tenant termination flow against Firebase Emulator with `CONTRACT_BILLING_SUMMARIES=true`, while documenting that this lifecycle is not enabled in Production on Spark Rules. Keep Production on its current Ruleset; do not run the summary migration or activate the feature flag.
- A deployable Production version requires a larger security-model reduction or a backend-mediated lifecycle (for example, the planned post-report Hybrid Backend). That exceeds this task's constraints and should be chosen explicitly rather than achieved by weakening client Rules.

### Status

Rules candidate is still **BLOCKED for Production deployment by the 256,000-byte executable ceiling**. The latest valid candidate Rules suites remain **65/65 PASS**, Flutter **162/162 PASS**, analyze and diff check **PASS**. No Production migration or document write occurred; active Production Rules were only read. Both iPhone 17 Pro and iPhone 17 remain booted.

## Hybrid termination API — Emulator implementation — 2026-12-25

### Implemented

- Added Owner-only `GET /api/contracts/:id/termination-preview` and `POST /api/contracts/:id/terminate` under `routes -> middlewares -> controllers -> services -> repositories`.
- Backend derives the Owner business identity only from verified Firebase ID token -> UID mapping -> active Users profile. It does not accept Owner ID, role, payment totals, or contract state from the request.
- The Admin Firestore transaction rechecks Owner/contract/property/room/lock/tenant relationships, summary-v2 and invoice/payment state; blocks unpaid or DRAFT invoices; handles request idempotency; records deposit settlement; ends the contract; releases room and lock; records terminal summary operation; and creates the Tenant notification.
- Flutter keeps the existing termination screen and uses a Clean Architecture API data source/repository/use cases. It sends the Firebase ID token, applies an API timeout, and has no Firestore-write or mock fallback on API failure. `API_BASE_URL` has no Production default.
- The app integration test routes termination through the actual AppRouter and local API. The separate Emulator Rules candidate denies direct Client SDK contract termination. The main candidate and its backups were not changed.
- Added Vietnamese Hybrid architecture/API docs and updated the Emulator demo guide. Backend is explicitly Emulator-only (`demo-rentflow`, Auth `127.0.0.1:9199`, Firestore `127.0.0.1:8099`).

### Verification

- Backend Auth + contract termination tests with the required Emulator environment: **12/12 PASS**. This includes Owner preview/termination, paid final-settlement invoice, idempotency, unpaid/DRAFT rejection, invalid/foreign/non-Owner/locked users, and forged request fields.
- Owner AppRouter integration on iPhone 17 Pro using Auth/Firestore Emulator and API at `127.0.0.1:3000`: **1/1 PASS**. It exercised the API-backed UI action and checked ended contract, AVAILABLE room, released lock, and Tenant notification.
- Flutter: **162/162 PASS**.
- `flutter analyze`: **PASS**; `git diff --check`: **PASS**.
- Hybrid candidate SHA-256: `4906879f06f307bb98e01c9e74cae0ec785a18c65e3f13380b16596a5c0ecc01`.
- Measured compiled executable through Firebase Rules API using a uniquely named inactive probe Release: **280,138 bytes**, over Firebase's 256,000-byte cap. The probe Release and probe Ruleset were deleted after measurement; the active `cloud.firestore` Release was not changed.
- Full Rules candidate regression was run against the Hybrid candidate: **113/119 PASS, 6 FAIL**. The same six failures were reproduced against the unmodified main termination candidate, so they predate the Hybrid-only direct-write denial: Tenant invoice list query (3 assertions), Property owner, Room owner (3 assertions), and Spark regression. No tests were removed/skipped/weakened. The termination-specific Hybrid Rules suite is **5/5 PASS**; service/utility **7/7 PASS**, maintenance Owner/Tenant **9/9 PASS**, and Manager maintenance **1/1 PASS** on their corresponding Emulator configs. Do not describe the complete Rules regression as passing.
- Initial unconfigured `npm test` correctly refused to run because Emulator environment variables were absent; reran with `FIREBASE_PROJECT_ID=demo-rentflow`, Auth and Firestore Emulator hosts, and all 12 Backend tests passed.

### Boundaries / remaining blockers

- The Flutter/Backend flow was verified for the Owner AppRouter transaction and Tenant notification persistence. A paired live Tenant UI session opening the exact just-terminated contract was not run in this turn.
- The Rules candidate still exceeds executable size and has the six existing cross-suite regressions. This work is not Production-ready: no migration, Production document write, Rules deploy, app cutover, or Production hosting was performed.
- Backend is intentionally guarded to Emulator only. Production requires a separately designed HTTPS hosting/IAM/secrets cutover and movement or equivalent protection for invoice create/delete/payment writes so clients cannot race or bypass summaries/termination. Do not enable summaries or point this API at Production.
- Both iPhone 17 Pro (`559F6EF0-7989-4CFB-8989-47FAD550D1D6`) and iPhone 17 (`C26D1802-1BC1-420D-A8FD-DED852E4E4BB`) are booted. Local Backend health and Firebase Emulator health returned success at final check.

Status: **HYBRID TERMINATION API IMPLEMENTED — EMULATOR VERIFIED — PRODUCTION BLOCKED** (Rules executable size and six Rules regression failures).

## Hybrid-only billing writes and Rules cleanup — 2026-12-25

### Changes in this continuation

- Added Emulator-only Backend invoice issuance at `POST /api/billing/invoices`.
  `BillingService` validates request shape and derives `ownerId` from the
  authenticated business profile. `BillingRepository.issueInvoice()` performs
  one Admin SDK transaction that checks active Owner/Manager scope, the current
  Manager assignment and `bills` permission, Owner/Tenant UID mappings, active
  contract, room, duplicate billing period, source utility readings/rates and
  service applications, rent method, item arithmetic, total, final settlement,
  and the existing summary before writing invoice, details, summary and notices.
  Repeated identical requests are idempotent; conflicting duplicate requests
  fail. Concurrent retries were tested.
- Cash payment and unpaid invoice deletion already had Backend endpoints; the
  repository now keeps their writes on atomic Admin transactions with summary
  updates and deletion audit. The Flutter Firestore repository dispatches
  issue/payment/delete to `BillingApiDataSource` when
  `HYBRID_BILLING_API=true`; network/API failure never falls back to a client
  Firestore write. The compile-time flag remains false by default to avoid an
  unconfigured Production API endpoint.
- In the Hybrid Emulator candidate, direct Client SDK create/update/delete is
  denied for `Invoices`, `InvoiceDetails`, `PaymentTransactions`, and invoice
  deletion audit/pointer documents. `ContractBillingSummaries` can only receive
  the initial summary alongside trusted client contract creation; clients
  cannot mutate summaries. Direct contract termination is denied as before.
  Existing reads remain scoped for Owner, Manager and linked Tenant.
- Updated the Manager Rules test to verify an issued invoice fixture for reads,
  then assert that a Manager's complete Client-SDK staged invoice/detail/
  summary/notification batch is rejected atomically. The positive Manager API
  issuance and assigned-property/out-of-scope checks are in Backend tests.
- Updated the Owner Property Rules assertion to reflect existing Owner read
  access to a Room belonging to the Owner's Property. This did not grant a new
  Rules permission.
- Preserved the prior candidate byte-for-byte at
  `firestore.hybrid.contract-termination.pre-backend-billing.rules`, SHA-256
  `4906879f06f307bb98e01c9e74cae0ec785a18c65e3f13380b16596a5c0ecc01`.

### Rules behavior and size

- Current candidate: `firestore.hybrid.contract-termination.proposed.rules`.
  SHA-256: `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Rules source decreased from 187,628 to 146,606 bytes. This is source size,
  not compiled executable size.
- Previous candidate measured through a Firebase Rules API probe at 280,138
  executable bytes. The new candidate was compiled/tested by Emulator but the
  Emulator does not expose the official compiled executable byte count. No
  Rules API call or Production access was made in this Emulator-only task, so
  the `<256,000` executable target is **not yet officially verified**.

### Verification

- Backend Auth + billing + termination suite: **20/20 PASS**. This includes
  Owner issue, Manager with scoped `bills`, nine electricity/water method
  combinations, forged property denial, duplicate and concurrent retry,
  payment idempotency/overpayment rejection, deletion/audit and termination
  race/retry tests.
- Firestore Rules suites ran individually with candidate config and each
  suite's proper project/feature flags: **124/124 PASS**. Suites include
  contract Owner (25), termination (5), invoice read-only (3), invoice Owner
  (30), invoice Tenant (4), Manager invitation (1), Owner Property (1), Room
  (7), Spark (11), Property read (2), Renter profile (4), Service/utility (7),
  Tenant linking (8), Owner utility readings (6), Owner maintenance (5), Tenant
  maintenance (4), and Manager maintenance (1). The suite files were run
  sequentially; a combined `node --test integration_test/*rules_test.js` run
  was not a valid aggregate because independent suites use separate emulator
  projects/config flags and colliding fixed fixture IDs.
- Flutter: **162/162 PASS**.
- `flutter analyze`: **PASS**. `git diff --check`: **PASS**. Backend JavaScript
  syntax checks for the modified billing repository, service, and integration
  test: **PASS**.
- No Production project was accessed; no migration, Rules deploy, Production
  write, commit or push occurred. Emulator demo was not intended to remain
  active after each `emulators:exec` test.

### Remaining boundaries

- The Backend is still locked to the Emulator. The current `HYBRID_BILLING_API`
  switch defaults false and no API Production URL exists. The candidate Rules
  therefore only supports a compatible Flutter build when it explicitly sets
  `HYBRID_BILLING_API=true` and points to a running API. The default/legacy app
  build is intentionally not compatible with the candidate's billing write
  denials; Production Rules remain unchanged.
- Contract creation and utility-reading capture are not newly migrated to
  Backend in this task. Their current client/Rules workflows remain. Contract
  lock writes serialize room occupation with termination; the atomic checks
  must be retained through any future move.
- Rules executable size is still an unresolved verification blocker. Do not
  describe the candidate as below 256,000 bytes without an official measurement.
- Flutter full suite verified API-independent unit/widget code. Backend API
  behavior and Client-SDK bypass denials were independently exercised on Auth/
  Firestore Emulator; a Simulator UI integration build with
  `HYBRID_BILLING_API=true` was not run in this continuation.

Status: **BILLING WRITE PATHS IMPLEMENTED THROUGH BACKEND — EMULATOR RULES/FLUTTER/BACKEND PASS — EXECUTABLE SIZE UNVERIFIED — PRODUCTION NOT DEPLOYED**.

### Final verification after adding Backend API datasource tests — 2026-12-25

- Full Flutter suite: **164/164 PASS** (`flutter test --reporter expanded`).
- Billing API datasource tests: **2/2 PASS**. Corrected the test to await
  `Completer.future`, then verified `flutter analyze`: **PASS**.
- `git diff --check`: **PASS**.
- Backend JavaScript syntax checks for billing repository, service, controller,
  and routes: **PASS**. The Auth + Billing + termination Emulator suite remains
  **20/20 PASS** from the full run above; no Backend implementation changed in
  this final verification.
- Rules regression remains **124/124 PASS** on the candidate, executed suite
  by suite with each suite's matching Emulator config and flags. No Rules source
  changed during this final verification.
- Candidate source hash remains
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`;
  source size is **146,606 bytes**. The preserved pre-billing candidate is
  **187,628 source bytes** (`4906879f06f307bb98e01c9e74cae0ec785a18c65e3f13380b16596a5c0ecc01`).
  These source sizes do not prove compiled executable size. No official size
  measurement for the new candidate was performed; the previous official
  measurement was **280,138 executable bytes**, so the under-256,000 target is
  still unverified and this work must not be reported as satisfying it.
- No Production API access, migration, Rules deployment, or Production writes
  occurred. No commit or push occurred.

Final status: **BACKEND BILLING AND TERMINATION PATHS EMULATOR-VERIFIED —
FLUTTER/RULES/BACKEND TESTS PASS — RULES EXECUTABLE SIZE UNVERIFIED —
PRODUCTION NOT DEPLOYED**.

## Production readiness continuation — 2026-12-26

### Backend hosting configuration

- Added strict runtime validation in `backend/src/config/runtime.js`: local and
  test runs require the demo project and Auth/Firestore Emulator hosts;
  Production rejects demo project IDs, any Emulator host variable, key-file
  credentials and project-ID mismatches. Production initializes Firebase Admin
  through ADC/workload identity and starts with API mutations paused unless an
  operator explicitly enables them.
- Added bounded one-process IP rate limiting, 32 KiB JSON request limit,
  request IDs, structured redacted logs, sanitized centralized errors,
  liveness/readiness endpoints, HTTP timeouts and graceful shutdown. Fixed the
  readiness probe to use a non-reserved Firestore collection identifier.
- Current runtime is Node `v26.13.1`; Backend declares Node 26. Node 26 is
  Active LTS in the Node.js release schedule.
- No Rules source changed. Candidate SHA-256 remains
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8` and
  previously measured compiled executable remains **219,741 bytes**.

### Final Emulator validation

- Current Hybrid candidate Rules: **124/124 PASS**. The 115-test base group
  ran against `firebase.hybrid-contract-termination.emulator.json` on
  `demo-rentflow` with `CONTRACT_RULES=1` and `SERVICE_RULES=1`; the 9
  maintenance cases ran with the same candidate Rules on
  `demo-rentflow-maintenance`. No older feature-specific Rules snapshot was
  substituted.
- Backend: **28/28 PASS** on Auth + Firestore Emulator. This includes auth,
  Owner/Manager scoping, invoice issue/payment/delete, contract termination,
  runtime guards, write pause, rate limiting, and health/readiness.
- ContractBillingSummaries migration Emulator suite: **5/5 PASS**. It covers
  no-write dry run, apply/idempotency, guarded rollback, inconsistent history,
  payment relation mismatch and concurrent migration locks. No Production
  migration was run.
- Flutter unit/widget suite: **164/164 PASS**; `flutter analyze`: PASS;
  `git diff --check`: PASS; modified Backend JavaScript syntax checks: PASS.
- Owner invoice AppRouter on iPhone 17 Pro: **1/1 PASS** on Hybrid Rules/API.
  Tenant invoice AppRouter on iPhone 17: **3 PASS, 1 SKIPPED**, with
  `BILLING_SHARED_INVOICE=true`; the shared Owner-issued invoice case passed.
  `LEGACY_PAYMENT_RULES` remains skipped because it asserts the old denial of
  a linked Tenant's own payment history, which is intentionally not the Hybrid
  permission model. `BILLING_SHARED_INVOICE` is no longer skipped in this
  invocation; it had been the second default skip when run without the flag.
- Owner contract termination AppRouter on iPhone 17 Pro: **1/1 PASS** against
  the Hybrid candidate and Backend. The test was aligned with the architecture:
  successful termination uses the API; direct Client SDK termination remains
  denied by the Rules suite. Its payment fixture now includes matching
  invoice/transaction relationship snapshots.
- The exact paired flow on both simulators—Tenant UI reads the *same* contract
  after Owner termination, then the room is re-let to another Tenant and the
  old account is denied the new Tenant's contract/profile—has not been run as
  one cross-device journey. Separate Owner termination and Tenant invoice
  journeys are verified. This acceptance gap remains explicit.

### Source and production readiness

- Updated `docs/architecture/hybrid-production-cutover.md` with the tested
  results, old-client Rules boundary, paused-write behavior, summary migration
  order, and rollback rule that never restores legacy direct billing writes
  after post-migration activity.
- No Production project was accessed. No migration, Rules deployment, hosting
  resource, paid service or Production write occurred. No commit or push was
  made. iPhone 17 Pro and iPhone 17 remain booted.
- Status: **APPLICATION READY — PARTIAL** (cross-device same-contract
  termination/rehire/privacy journey still unverified); **HOSTING READY —
  source-code level** (no live host or workload identity provisioned);
  **PRODUCTION CUTOVER READY — NO** (no hosted staging rehearsal and the
  paired lifecycle acceptance gap remains).

## Final Hybrid validation continuation — 2026-12-26

### Rules executable size (Firebase Rules API)

- Verified candidate SHA-256 before creating a temporary measurement probe:
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Firebase Rules API compiled executable: **219,741 bytes**. This is the
  executable size, not the 146,606-byte source file size.
- Relative to the earlier 280,138-byte measurement, executable size decreased
  by **60,397 bytes**. Remaining capacity under 256,000 bytes: **36,259 bytes**.
- Used a separate temporary Ruleset/Release for measurement. Removed the probe
  afterwards and verified the active `cloud.firestore` Release stayed on
  `bb41d819-6896-4341-a6c3-d435f5fdf8c8`; Production was not changed.

### Emulator checks completed

- Backend suite after adding regression coverage: **22/22 PASS**. Added coverage
  for owner-scoped recurring service issuance and cleanup of normalized detail
  documents when deleting an invoice that also has embedded snapshots.
- Flutter suite: **164/164 PASS**.
- `flutter analyze`: **PASS**. `git diff --check`: **PASS**. JavaScript syntax
  checks for the changed server, billing service, and billing repository: PASS.
- Owner invoice AppRouter on iPhone 17 Pro with Auth/Firestore Emulator and
  Backend API: **1/1 PASS**. It exercised regular issuance, duplicate rejection,
  final-settlement with and without an invoice source, cash payment, deletion,
  tenant notification/read visibility, and direct Client SDK attack denials.
- Tenant invoice AppRouter on iPhone 17: **2 PASS, 2 SKIPPED**. The executed
  cases read the shared Owner-issued invoice. The skipped cases were not
  represented as passing.
- Owner contract AppRouter on iPhone 17 Pro: **1/1 PASS** on the contract
  Emulator config; it exercised the API termination form/action, notification,
  room release, and replacement contract. The legacy preflight portion of this
  test uses its non-Hybrid contract Rules config; direct termination denial on
  the Hybrid candidate is covered separately by Rules/SDK checks.
- Both iPhone Simulators remain booted. No Production data was read or written.

### Rules regression accounting

- No Rules source changed in this continuation. The last complete, properly
  paired Rules regression recorded above remains **124/124 PASS**.
- A fresh attempt to invoke legacy suites individually with their older
  feature-specific Rules files was stopped after those configs produced
  mismatched failures (including direct writes that the consolidated Hybrid
  candidate intentionally routes through Backend). This was not a valid
  aggregate test of the current Hybrid candidate and is not counted as a new
  candidate regression result. The current candidate's SDK-bypass behavior was
  exercised in the Owner invoice AppRouter test. A future full Rules rerun must
  use a documented suite-to-candidate harness rather than mixing the older
  per-feature snapshots.

### Hosting / production boundary

- Backend remains Emulator-only: `backend/src/config/firebase.js` rejects any
  project other than `demo-rentflow` and requires Auth and Firestore Emulator
  hosts. No Production credentials or Admin access are configured in this
  workspace.
- Production hosting, HTTPS termination, workload identity/IAM, a distributed
  rate-limit store, production health/readiness, monitoring, and coordinated
  old-client cutover/rollback are not provisioned or verified. No migration,
  deploy, paid service, or Production write was performed.
- Final status: **BLOCKED — emulator validation and executable-size target
  pass; hosting and safe Production cutover are not ready.**

## Final same-data cross-device lifecycle run — 2026-12-27

- Kept the existing `demo-rentflow` Auth/Firestore Emulator data. No Emulator
  reset or re-seed was performed between the Owner and Tenant stages.
- The shared journey used the existing Owner-issued/paid invoice fixture and
  the same old contract and room. `TENANT_BEFORE` had already passed on iPhone
  17 before the termination stage: Tenant saw the active contract, paid invoice
  state, payment history and payment notification.
- `OWNER_TERMINATE` passed on iPhone 17 Pro against the running Backend and
  Hybrid candidate. The Owner API flow ended the old contract; the room became
  `AVAILABLE`; the Owner created a replacement contract in that same room and
  linked a different Tenant account. A retry of the stage reused the persisted
  ended/re-let state rather than repeating termination.
- `TENANT_AFTER` passed on iPhone 17. The former Tenant saw the ended contract,
  termination notification and both historical invoices with zero remaining.
  The real Tenant AppRouter showed the old contract and did not render the new
  Tenant's name. Firestore Client SDK reads of the replacement Contract,
  replacement Tenant profile and deterministic next-period invoice path all
  returned `permission-denied`.
- The test does not create a replacement invoice: the shared Emulator property
  currently has overlapping legacy `UtilityRates` for both utility types, and
  the production catalog correctly rejects ambiguous rates. No invoice or
  success state was fabricated to bypass this validation. This leaves the
  narrower assertion about a *persisted* replacement invoice unverified; access
  to its deterministic path was denied and the former Tenant's historical
  invoices remained visible.
- Regression after the Owner catalog lifecycle fix and integration updates:
  Flutter **164/164 PASS**; `flutter analyze` **PASS**; `git diff --check`
  **PASS**. The Hybrid candidate was unchanged at SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- iPhone 17 Pro, iPhone 17, Backend on port 3000, and Auth/Firestore Emulator
  on ports 9299/8299 remain running. No Production access, migration, deploy,
  commit or push occurred.
- Updated application code: `firestore_owner_invoice_repository.dart` now
  uses actual `move_out_date` for ended contracts when determining their
  billable interval; original planned `end_date` remains intact for history.
  Added/updated same-data integration coverage in
  `final_cross_device_lifecycle_test.dart` and the shared invoice fixture in
  `owner_invoice_firestore_emulator_test.dart`.
- Status: **BLOCKED FOR FULL CROSS-DEVICE ACCEPTANCE** until a replacement
  invoice is issued against a non-ambiguous utility-rate schedule and the old
  Tenant is tested against that existing invoice document. The termination,
  re-let, former-Tenant history and current SDK-denial checks passed.
  **HOSTING READY — source-code level. PRODUCTION CUTOVER READY — NO.**

## Cross-device acceptance completed — 2026-12-27

- Confirmed the Emulator demo-data overlap: the old electricity rate began
  2020-01-01 and had no end, while the replacement rate began 2027-01-01.
  Updated only `UtilityRates/invoice-electricity-rate-1798377257304306` in
  `demo-rentflow` Emulator so its `effective_to` is `2027-01-01T00:00:00Z`.
  The water schedule already ended at that same boundary. Historical invoice
  line snapshots were not edited. No rate validation was removed or weakened.
- Re-ran Owner stage on iPhone 17 Pro. It reused the persisted replacement
  contract, issued the deterministic 01/2027 regular invoice through
  `FirestoreOwnerInvoiceRepository` → Backend API, and confirmed it in
  Firestore with the Owner invoice list UI.
- Re-ran Tenant stage on iPhone 17. The replacement Tenant's Client SDK and
  bill list UI could read the issued invoice; the Tenant also read its invoice
  detail query and direct detail document. The former Tenant retained the old
  terminated contract and both paid historical invoices. Its Client SDK was
  denied direct reads of the replacement Contract, Invoice, InvoiceDetail and
  Tenant profile, and denied list queries scoped to the replacement Tenant for
  both Invoices and InvoiceDetails. The old Tenant UI did not show the new
  Tenant's name.
- Combined with the already-passing `TENANT_BEFORE` stage and Owner termination
  stage, the same-data cross-device sequence is now complete without reset or
  reseed between stages.
- Final Flutter suite: **164/164 PASS**; `flutter analyze`: **PASS**;
  `git diff --check`: **PASS**. Firestore Rules candidate unchanged, SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Backend and Auth/Firestore Emulator stayed running; both iPhone Simulators
  remain booted. No Production access, migration, deployment, commit or push.
- Status: **APPLICATION READY — FULL CROSS-DEVICE ACCEPTANCE PASSED. HOSTING
  READY — SOURCE-CODE LEVEL. PRODUCTION CUTOVER — PENDING HOSTING AND STAGING.**

## Production Hybrid deployment attempt — 2026-12-27

### Preserved baseline

- No application source, Firestore Rules, migration code, or Emulator data was
  changed by this deployment attempt.
- Candidate `firestore.hybrid.contract-termination.proposed.rules` was
  re-hashed: **866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8**.
  Prior isolated Rules API measurement remains **219,741 executable bytes**;
  this attempt did not create a new probe or measure against Production.
- Prior complete local results remain the latest valid evidence: Backend
  **28/28**, Hybrid Rules **124/124**, Flutter **164/164**, migration Emulator
  **5/5**, with the AppRouter/cross-device journey recorded above. No source
  changed, so these were not mechanically rerun.

### Production read-only verification and remaining blockers

- The live Firebase Rules API returned Production Ruleset
  `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`, source
  size 169,873 bytes. The existing Rules backup at
  `docs/firebase/backups/firestore-production-before-contract-termination-bb41d819-6896-4341-a6c3-d435f5fdf8c8.rules`
  has the same byte count and SHA-256 as the live API response.
- A read-only Admin SDK probe passed. A read-only migration dry-run covered 4
  Production contracts and was **4/4 valid**; ledger totals were 2 invoices,
  10,998,851 VND invoiced and paid, zero outstanding and zero unpaid. A
  relationship audit read 2 Properties, 4 Rooms, 5 Tenants, 9 InvoiceDetails,
  2 PaymentTransactions and zero ContractBillingSummaries; all checked
  relationships existed. No contract summary was migrated.
- A status-only `gcloud projects describe rentflow-2026` check failed, so the
  project/IAM control-plane access needed to configure a hosting workload
  identity is not verified. No token or credential file was read or printed.
- There is no hosted staging endpoint, authenticated host CLI session, or
  attached workload identity. Local Emulator tests do not satisfy the hosted
  staging requirement.
- Current free-host constraints were checked and recorded in
  `docs/architecture/hybrid-production-cutover.md`: AI Studio Starter is
  eligibility-gated and the documented source import route is GitHub; Vercel
  Hobby is restricted to personal/non-commercial use and no logged-in Vercel
  session exists; normal Firebase Cloud Run setup needs Cloud Billing, which
  is forbidden for this task.

### Not performed

- No Production data export, migration apply, Rules deploy, Flutter Production
  build, Production smoke test, commit, or push. No Production data was
  changed.
- The historical snapshots were not treated as the live baseline; the exact
  Rules backup above was byte/hash verified against the current live API.

### Documentation and runtime state

- Added `docs/api/hybrid-backend.md` with routes, authentication, authorization,
  Emulator usage, and Production gate.
- Updated `backend/README.md` and
  `docs/architecture/hybrid-production-cutover.md` to record this attempt and
  the safety blockers.
- `git diff --check`: **PASS** after documentation changes.
- Backend `/api/health/live` and `/api/health/ready`: **PASS** on local
  `demo-rentflow` Emulator. Backend port `3000`; Auth Emulator `9299`;
  Firestore Emulator `8299`.
- iPhone 17 Pro and iPhone 17 remain booted.

### Status

**BLOCKED — HOSTED STAGING AND HOST WORKLOAD IDENTITY NOT AVAILABLE.** The
live Production Rules baseline, backup and read-only data dry-run are verified;
no Production resources or data were changed. To continue, authenticate the
intended Google account in the normal `gcloud` CLI, ensure it has narrowly
scoped permissions to configure staging workload identity, and provide an
eligible no-cost hosting account/plan contractually suitable for the app.
Then rehearse staging and resume the exact cutover sequence.

## Hosting/Staging continuation — 2026-12-27

### Completed

- The owner confirmed the project is currently a non-commercial academic demo
  and selected Vercel Hobby for this phase. This is separate from future
  commercial use.
- Firebase Staging `rentflow-staging-2026` was confirmed, kept on the free
  tier, and configured with Firestore Native Standard in `asia-southeast1`,
  Auth email/password, and iOS/Android app registrations.
- Staging Rules deployment was verified via Rules API: Ruleset
  `b738e500-48fa-491a-827e-1d4e1fb05187`, candidate SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Firebase Auth and local staging API `/api/auth/me` passed for synthetic
  Owner, bills-only Manager and Tenant. Staging Rules denied a direct Client
  SDK invoice create (403). No Production document was written.
- Staging migration dry-run/apply/verify/rollback was run against the three
  synthetic contracts; each stage had 3/3 valid rows. The rollback restored
  their Staging summaries to the pre-migration state.
- Added the keyless Vercel OIDC → Google Workload Identity credential adapter,
  Vercel Express entry discovery, and unit tests. Backend suite: **31/31 PASS**
  using the configured Emulator project and ports. No service-account key was
  created.

### Remaining blockers

- Although the owner reported completing Vercel login, the workspace shell's
  safe `vercel whoami` status check still reports logged out. Until that same
  workspace can authenticate, the Vercel Staging project, issuer/project
  claims, scoped WIF provider and hosted HTTPS deployment cannot be configured.
- Therefore there is no hosted Staging API URL yet. The observed three-role
  Auth/API and Client-SDK Rules tests were against the local Staging API and
  actual Staging Firebase, not HTTPS hosting. The two-device hosted acceptance
  and Production migration/cutover have not run.
- Do not run Production migration, Rules deploy or enable summary writes until
  hosted Staging integration, the exact Production cutover and rollback
  rehearsals, and post-deploy verification all pass. The Production Rules
  baseline remains the verified `bb41d819-6896-4341-a6c3-d435f5fdf8c8` at SHA
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.

### Files added or changed in this continuation

- `lib/core/network/firebase_environment.dart` and generated Staging Firebase
  options; staging native Firebase config files.
- `firebase.staging.json`, `scripts/seed_contract_termination_staging.js`,
  staging opt-in in `scripts/migrate_contract_billing_summaries.js`, and its
  migration guard regression test.
- `backend/src/config/runtime.js`, `backend/src/config/firebase.js`,
  `backend/src/config/vercel-wif-credential.js`, `backend/src/local-server.js`
  (local entry), `backend/src/app.js`, package manifests, WIF tests and docs.
- `backend/src/server.js` was renamed to `backend/src/local-server.js` so
  Vercel auto-detects the exported Express app at `src/app.js` as the sole
  entry point; local `npm start` still runs the same server lifecycle.

No Production data, Rules, or project resources were changed in this
continuation. Both iPhone simulators remain booted.

## Hosted Staging continuation — Vercel session verified (2026-12-27)

- The user authenticated Vercel CLI in the backend workspace. A non-printing
  `whoami` check passed. `vercel inspect` reports the staging deployment
  `dpl_UkwqgtZbCFXrELzyWx2XSjP3taR1` as **READY** at
  `rentflow-backend-staging.vercel.app`.
- HTTPS `/api/health/ready` returned HTTP 200 with Staging environment,
  Firestore ready, and writes enabled. This is the isolated Staging Vercel
  project; no Production backend was deployed.
- Staging remains project `rentflow-staging-2026`. Its active Ruleset is
  `b738e500-48fa-491a-827e-1d4e1fb05187`, matching the Hybrid candidate
  SHA-256 `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Keyless Vercel OIDC → GCP Workload Identity is scoped to the staging Vercel
  project/environment and staging Firebase service account. No service-account
  key was created. Hosted HTTPS checks already passed Owner, bills-only
  Manager, Tenant, invoice issue/idempotent retry, direct Client SDK denial,
  partial and full cash payment, and Tenant paid-state reads. These used only
  synthetic Staging data.
- Re-ran current code checks: Backend **32/32 PASS** with
  `FIREBASE_PROJECT_ID=demo-rentflow`, Auth Emulator `127.0.0.1:9299`, and
  Firestore Emulator `127.0.0.1:8299`; Flutter **164/164 PASS**;
  `flutter analyze` **PASS**; `git diff --check` **PASS**. The first Backend
  invocation without Emulator environment variables correctly failed closed;
  it was rerun with the required exact project and hosts.
- Vercel/Https health and build were confirmed, and both iPhone 17 Pro and
  iPhone 17 were booted. Staging builds were launched on both devices with
  `FIREBASE_ENV=staging`, the hosted HTTPS API URL,
  `HYBRID_BILLING_API=true`, and `CONTRACT_BILLING_SUMMARIES=true`; Xcode build
  completed and both apps launched.
- Hosted Staging termination API was exercised for the synthetic
  `rfstg_contract_no_invoice` after its existing synthetic invoice was paid.
  The Backend transaction ended the contract and returned the expected room
  ID. A Staging Tenant Firebase Client REST session then read the ended
  contract, its issued invoice, invoice detail, and termination notification;
  all four reads returned 200. This is a hosted API + Rules check, not proof of
  the two-device UI flow.
- Re-ran the Production migration in dry-run mode only: **4/4 valid**, 2
  invoices, 10,998,851 VND invoiced and paid, zero outstanding and zero unpaid.
  No summary was written. The Production Rules API was re-read and still
  reports Ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8` with SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
- The running iPhone UI is not yet accepted as Staging evidence: its visible
  Tenant contract does not match any of the three synthetic Staging contract
  IDs, and the Owner dashboard repository is still `MockOwnerDashboardRepository`
  in `RentFlowApp`. Treat the session as stale/mismatched until an explicit
  Staging sign-in and matching fixture data are verified on device. No
  Production write was made.

### Still required before any Production write

- Finish confirming both Flutter Staging apps launch and authenticate against
  Staging, then perform/verify the complete Owner/Tenant contract termination
  path through the UI with the hosted API. Emulator/API route tests are not a
  substitute for this UI acceptance.
- Rehearse the exact Production migration lock/cutover/rollback sequence on
  Staging, including old-client denial and no summary bypass after cutover.
- Obtain and verify an immutable Production data backup and a coordinated
  rollback plan immediately before any migration. The Rules backup is not a
  data backup. The last read-only Production audit and dry-run are recorded in
  the preceding sections and must be repeated under write control.
- Do not migrate Production summaries or deploy Production Rules until those
  gates pass. No Production document, Ruleset, or feature flag was changed by
  this continuation.

### Current status

**STAGING API — VERIFIED; STAGING FLUTTER UI ACCEPTANCE — BLOCKED by a
stale/mismatched screen state and the Owner dashboard mock. PRODUCTION CUTOVER
— BLOCKED pending valid UI acceptance, exact cutover/rollback rehearsal, and
fresh Production data backup under write control.** Earlier paragraphs in
this file record historical blockers and are superseded by this dated section.

## Staging Flutter isolation follow-up — 2026-12-28

### Fixes

- `FirebaseEnvironment` binds Staging to the named app `rentflow-staging` and
  Emulator to `rentflow-demo`; Production keeps the default app. It checks the
  actual Firebase `projectId` and fails closed when it differs from the
  selected environment.
- Owner Dashboard now uses `FirestoreOwnerDashboardRepository` whenever
  Firebase is initialized. It reads real Owner-scoped Properties, Rooms,
  Invoices, Contracts and Notifications from the selected Firebase app and
  does not substitute demo values on read failure.
- App initialized for Staging/Production uses Firestore Room and Renter
  repositories. Tests that use mock dashboards inject mocks explicitly.
- Added `test/core/network/firebase_environment_test.dart` and updated
  `lib/ARCHITECTURE.md`.

### Verification

- Flutter: **165/165 PASS**.
- Backend with Auth and Firestore Emulators on ports 9299 and 8299: **32/32
  PASS**. First run occurred before Auth Emulator was available and failed
  connection-refused; the full suite passed after starting Auth Emulator.
- `flutter analyze`: **PASS**. `git diff --check`: **PASS**.
- Rules candidate unchanged: SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
  Existing full Rules regression baseline is 124/124; no Rules file changed.
- Vercel Staging remains READY and hosted `/api/health/ready` returns HTTP 200
  with Staging environment and Firestore ready.
- Both simulators show the clean Staging login screen. This proves launch and
  environment separation, not authenticated two-device acceptance. No Staging
  user was signed in during this check.
- Read-only `gcloud projects describe rentflow-2026` now succeeds. It does not
  confirm Production WIF/deployment permissions or perform a mutation.

### Remaining Production gates

- No Production data, Rules, Backend, or feature flag changed.
- `CONTRACT_BILLING_SUMMARIES` and Hybrid billing API default to disabled in
  Flutter source; no summary migration has been applied to Production.
- Still required: authenticated Staging UI acceptance; complete Staging
  cutover/old-client-denial/rollback rehearsal; Production-specific Vercel
  workload identity and paused deployment; fresh immutable Production data
  backup; and a write-controlled migration audit. Do not migrate or deploy
  before these gates pass.

## Manual demo sign-in — resolved

The earlier Keychain sign-in probe found a stale stored password. Per the
user's later instruction, the stale Keychain item was not used again. The user
manually signed into both recreated Staging accounts on the existing
simulators with their new passwords; the current session was then verified
against Staging Auth and hosted `/api/auth/me`. No password was read or changed
by the agent.

## Staging Owner/Tenant account relink — 2026-12-28

- Explicit Admin SDK target guard confirmed project
  `rentflow-staging-2026`; no Emulator host variables were set.
- Firebase Auth now resolves Owner UID `YNNawrPtISdXrtgzPdlSe6Qebs23` and
  Tenant UID `ZyV8308C3gbxP4mnAlC47Vn96SB3`. Both accounts are enabled. The
  Staging demo emails use the `.invalid` domain and cannot receive real
  verification mail, so their `emailVerified` flags were set true to match the
  original synthetic Staging seed. No password was changed.
- Before repair, `AuthUidMappings` and business records still referenced the
  seed UIDs `rfstg_owner_demo_01` and `rfstg_tenant_demo_01`. In one Staging
  Firestore transaction, their mappings were moved to the new Auth UID paths,
  and exact old UID values were replaced across the 13 existing collections.
  **33 business documents** were updated; property, room, contract, invoice,
  detail, payment, notification, manager assignment, lock and billing-summary
  document IDs/content otherwise remain in place. The Manager identity and
  assignment remain unchanged, with its Owner scope updated to the new Owner
  UID.
- Post-write audit: new Owner mapping/profile are active and match; new Tenant
  mapping/profile are active and match; Owner still has 1 property, 3
  contracts and 4 invoices; Tenant profile still links to 3 contracts and 4
  invoices; **zero exact references to either old UID** remain in all 13
  top-level collections. No data reset or reseed was performed.
- A recursive follow-up found and fixed one nested stale reference at
  `ManagerAssignments/rfstg_manager_demo_01/properties/rfstg_property_01`.
  The transaction updated only its `owner_id`, after verifying the parent
  assignment and Property already belonged to the new Owner. A second full
  scan covered **40 documents including 1 subcollection**, and found **zero**
  old UID values or document-path references.
- A keychain-only Firebase password sign-in probe used the stored item
  `RentFlow Staging demo password` / `rentflow-staging-demo` entirely in
  memory, with no password or token output. Firebase Auth rejected it with
  `INVALID_LOGIN_CREDENTIALS` for the newly recreated accounts. Thus the
  Keychain value is stale or differs from the new password. UI login and
  hosted `/api/auth/me` with actual passwords remain unverified. The user must
  update that Keychain item to the current password locally (without sending
  it) before the visual acceptance can continue.
- No Production project was touched. Staging UI acceptance and all Production
  cutover gates remain pending.

## Manual Staging sign-in and Production backend preparation — 2026-12-28

- The user manually signed into the recreated Owner and Tenant Staging accounts
  on the two existing simulators. The old Keychain password was not read or
  used. The live sessions resolve to Staging project `rentflow-staging-2026`;
  Owner and Tenant fixture links survived the UID migration. Owner's real
  Firestore dashboard loads 1 property and 3 rooms; Tenant's real dashboard
  shows `rfstg_contract_paid`.
- Added `integration_test/staging_live_session_acceptance_test.dart`. It
  checks the existing Firebase session, exact project ID, verified account,
  authenticated HTTPS `/api/auth/me`, and the actual Owner termination preview
  for `rfstg_contract_paid`; the Tenant branch checks the visible linked
  contract in the real `MyApp` router. It passed on iPhone 17 Pro (Owner) and
  iPhone 17 (Tenant). This is authenticated fixture/route acceptance; it does
  **not** execute a new invoice/payment/termination write journey through
  button taps on the devices.
- The Owner dashboard's previous broad Firestore invoice/contracts queries
  were denied by Staging Rules. The repository now reads those records within
  each Owner room scope (bounded concurrent room queries); the Owner dashboard
  now loads from real Staging Firestore. No Rules were changed.
- Latest local verification: Flutter **165/165 PASS**; Backend **32/32 PASS**
  against `demo-rentflow` Auth/Firestore Emulators on 9299/8299;
  `flutter analyze` **PASS**; `git diff --check` **PASS**. The first standalone
  Backend run omitted required Emulator variables and failed closed (3
  integration files); the correctly configured run passed all 32. Staging
  live integration: **1/1 PASS on each iPhone**.
- Production Rules were read again through Firebase Rules API and match
  ruleset `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
  Exact Rules bytes and hash metadata are backed up at
  `docs/firebase/backups/firestore-production-live-bb41d819-6896-4341-a6c3-d435f5fdf8c8.rules`
  and the adjacent JSON file. No Production Rules or business documents were
  changed. A fresh read-only migration dry-run found **4/4 valid contracts**,
  2 invoices, 10,998,851 VND invoiced/paid and 0 outstanding.
- A separate Production Vercel project `rentflow-backend-production`, GCP
  Workload Identity Pool/provider restricted to that Vercel Production project,
  and service account `rentflow-api-production@rentflow-2026.iam.gserviceaccount.com`
  are configured. The service account has `roles/datastore.user`; it has no
  key file. The Backend is deployed at
  `https://rentflow-backend-production.vercel.app`; `/api/health/ready` returns
  HTTP 200 and confirms Admin Firestore connectivity. `API_WRITES_ENABLED=false`
  in Vercel Production, so this deployment cannot perform invoice, payment, or
  termination writes. This is prepared read-only hosting, not an activated
  billing/termination cutover.
- Production migration, Production Rules deployment, Flutter Production
  cutover and summary activation remain **not performed**. The live two-phone
  test did not complete the requested full business mutation path or exact
  old-client lock/cutover/rollback rehearsal. The migration dry-run is not an
  immutable data backup. Before mutation, take a fresh protected backup of all
  migration inputs and existing summaries under a write freeze, rehearse the
  exact sequence on Staging, and test post-cutover rollback behavior. Keep
  `API_WRITES_ENABLED=false` and summary/Hybrid Flutter cutover disabled until
  those steps pass. Do not report Production termination as live yet.

## Continuation — Tenant Staging invoice acceptance and cutover gate — 2026-12-28

### Completed

- Reused the existing authenticated Staging Tenant session on iPhone 17 and
  the hosted HTTPS Backend. The real `MyApp`/AppRouter path showed the ended
  prior contract, its invoice history, paid state and termination notices.
- Firebase Client SDK checks in the same integration test denied: direct read
  of the replacement contract, direct read of its Tenant profile, and a query
  for contracts by the replacement Tenant ID. The Tenant bill list repository
  also returned and rendered the historical January invoices.
- Diagnosed the Tenant bill-list failure from the actual repository read:
  current embedded line snapshots intentionally omit duplicate owner/Tenant
  relationship fields, while the parser treated their IDs as legacy
  `InvoiceDetails` and rejected them. Additionally, old invoices store
  `issued_at` and old detail rows store `name`. The mapper now distinguishes
  embedded snapshots from legacy detail documents and accepts those legacy
  field names/timestamps. This is a read-only compatibility fix; Firestore
  Rules and Staging business data were not changed.
- `integration_test/staging_live_session_acceptance_test.dart` on iPhone 17:
  **1/1 PASS** after the fix. `flutter test --reporter expanded`:
  **165/165 PASS**. `flutter analyze`: **PASS**. `git diff --check`: **PASS**.
- Prior same-cycle Staging Owner UI run recorded the existing invoice's
  partial and full cash payment through hosted Backend, then termination and
  creation of a replacement contract. The current data confirms the prior
  contract is `ENDED`, its invoice is fully `PAID`, the room was released and
  now has one replacement active contract. No reset/reseed was done.

### Still not proven; Production remains blocked

- This continuation did not issue a new invoice through the Owner UI. Existing
  Staging HTTPS/API acceptance previously covered issue/idempotent retry, but
  that is not the requested new Owner UI issuance journey.
- The current replacement Tenant profile has no linked `Users`/Auth identity.
  The old Tenant's denials for replacement contract/profile are proven, but
  visibility denial for a real invoice belonging to a separately authenticated
  replacement Tenant has not been tested.
- Staging invoice deletion and Manager permission were not exercised through
  the live UI in this continuation. Existing Backend/Rules regression results
  remain in earlier entries; they do not replace these requested live checks.
- No exact Staging cutover/rollback rehearsal was completed: no coordinated
  API write freeze, immutable data backup/checksum, locked migration, Rules
  deploy, API write enable, or rollback after a post-migration Hybrid write
  was run as one controlled sequence. Existing migration Emulator tests and
  earlier synthetic Staging dry-run/apply/verify/rollback do not cover the
  required post-Hybrid-transaction rollback safety gate.
- Therefore no Production migration, Rules deployment, API write activation,
  or Flutter Production connection was attempted. `API_WRITES_ENABLED=false`
  remains the Production hosting posture. The last recorded Production Rules
  baseline/backup remains in the prior dated checkpoint entry; this turn did
  not read or mutate Production.

Status: **TENANT STAGING UI ACCEPTANCE — PASS; FULL STAGING CUTOVER — NOT
REHEARSED; PRODUCTION CUTOVER — BLOCKED.**

## Continuation — Staging legacy invoice deletion and verification — 2026-12-28

- Tenant invoice compatibility fix stayed in place: embedded current line
  snapshots are validated as embedded snapshots; legacy documents use the
  complete legacy relationship checks, with `issued_at` and `name` as
  historical fallbacks.
- Added a Backend deletion path for legacy issued invoices that lack
  `detail_ids`/`detail_count`. It derives IDs only from the transaction's
  `InvoiceDetails` query, caps lines at seven, verifies all owner/contract/
  property/room/tenant/period relationships, verifies each signed amount and
  verifies the sum equals the invoice total. Missing/mismatched data still
  fails closed.
- Backend Emulator suite: **33/33 PASS**. The new legacy delete case passes;
  existing paid invoice and Manager delete denials pass.
- Deployed the Backend patch to the linked Staging Vercel project only:
  `rentflow-backend-staging`, deployment
  `dpl_yDzLT1U8vwCNBGMJAMxHbPie1KVe`. HTTPS readiness returned `ready` for
  Staging.
- Owner iPhone 17 Pro performed deletion of the existing unpaid legacy
  invoice in the real details UI. The test runner's direct Client SDK read
  after deletion received `permission-denied` because Rules do not authorize a
  get for an absent document; it was not a failed delete. A separate Staging
  Admin SDK verification confirmed the invoice was absent, normalized details
  were removed, the audit pointer and matching audit snapshot existed, and the
  contract summary unpaid count was zero. The synthetic invoice is consumed;
  no reset/reseed was used.
- Final local Flutter suite after changes: **165/165 PASS**;
  `flutter analyze` **PASS**; `git diff --check` **PASS**. The Tenant
  Staging AppRouter acceptance passed **1/1** on iPhone 17 after the read fix.
  Rules were not changed; the Hybrid candidate hash remains
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.

### Current stop gate

New invoice issuance through the Owner UI is not yet demonstrated on Staging;
Manager invoice/delete UI is not exercised on Staging; and the current
replacement Tenant has no linked Firebase Auth account, so the real-new-Tenant
invoice privacy case cannot be exercised with the two existing sign-in
sessions. Most importantly, there is still no complete hosted Staging
write-freeze/backup/migration/Rules/API-enable rehearsal and no rollback test
after a post-migration Hybrid transaction. No Production Rules, data, Backend
settings or Flutter environment were changed in this continuation. Therefore
status remains **PRODUCTION CUTOVER BLOCKED**.

## Staging cutover rehearsal continuation — 2026-12-28

- Verified current Firebase Rules API state without exposing OAuth material:
  Staging release `b738e500-48fa-491a-827e-1d4e1fb05187` matches the exact
  Hybrid candidate SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- Staging write-freeze rehearsal used the hosted Vercel Staging project only.
  With `API_WRITES_ENABLED=false`, hosted `POST /api/billing/invoices` returned
  HTTP 503 / `WRITES_PAUSED`. The first CLI removal attempt was refused by
  automatic destructive-action review; the existing variable was safely
  overwritten to `true` instead, then Staging alone was redeployed as
  `dpl_8uNegzMjBpiA5G1JDQiLMgEd82M7`. Readiness reports Staging, Firestore
  ready, and writes enabled. Production was not changed.
- Created two isolated synthetic rehearsal contracts and checked dry-run.
  Backup after fixture setup:
  `/tmp/rentflow-staging-cutover-backup-1798473016317.json`, SHA-256
  `8c590d8591bb676905d4059f37ed8423b88ee8c03b6a34990e8dd5163027ff37`.
  Final rehearsal snapshot after the transaction:
  `/tmp/rentflow-staging-cutover-backup-1798473383799.json`, SHA-256
  `bd099ea8dd16052c1eb35ffd0245b64f684e05c858a119ba476f2ef3aa287758`.
- Applied migration for `rfstg_contract_cutover_pre` and `..._post`; verified
  schema 2, initialized summaries, zero locks. Pre-transaction rollback
  returned `ROLLED_BACK` for `..._pre`; its source invoice remained.
- Using the logged-in Manager UI on iPhone 17 and real HTTPS Staging API,
  issued `rfstg_room_cutover_post_202703`. The invoice is `UNPAID`, 6,575,000
  VND, created by the Manager UID; the summary changed atomically from 0 to 1
  unpaid invoice with `last_operation_type=INVOICE_ISSUED`. Firestore Client
  SDK delete was denied and Backend DELETE returned HTTP 403 for Manager.
- Rollback after the Hybrid write returned `ROLLBACK_REFUSED_LOCK_RETAINED`.
  Admin verification found two invoices, one payment, outstanding 6,575,000
  VND and summary count 1. Only the exact rehearsal lock was then removed in a
  transaction after validating contract ownership, invoice ledger and summary;
  the invoice, payment, summary and history were preserved. Fresh dry-run
  returned valid with 13,075,000 invoiced, 6,500,000 paid and 6,575,000
  outstanding. Staging API writes remain enabled and no lock remains.
- Fixed a Manager identity regression: `ManagerRouter` had read Firebase Auth
  directly from `FirebaseEnvironment.app`, which threw in widget routes before
  Firebase initialization. `AuthUser` now carries the Firebase UID from the
  Firebase repository, while mock sessions use their local ID. Four Manager
  widget tests pass. Full Flutter: **206/206 PASS**; Backend Emulator:
  **33/33 PASS**; `flutter analyze`: **PASS**; `git diff --check`: **PASS**.
  Live Manager AppRouter against HTTPS Staging: **1/1 PASS** after this change.
- Production read-only checks: project `rentflow-2026`; Backend readiness is
  healthy with writes paused; live Rules remain ruleset
  `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
  Candidate is not live. Fresh migration dry-run is **4/4 valid**, 4 invoices,
  10,998,851 VND invoiced and paid, zero outstanding. No Production backup
  under write freeze, migration, Rules deploy, API activation or business data
  write was performed.

### Remaining Production gate

The old Tenant UI/SDK must be tested against the newly issued post-migration
invoice and its actual `InvoiceDetails`. The iPhone 17 is currently signed into
the Manager test account; the Owner remains on iPhone 17 Pro. An Admin custom
token attempt failed closed because current ADC cannot sign custom tokens
(`iam.serviceAccounts.signBlob`) and service-account impersonation was
unavailable. Do not use stale Keychain credentials or add privileged identity.
The user was asked to sign the existing Tenant account back into iPhone 17
without sharing the password. Until that check completes, do not freeze or
mutate Production.

The inspected Production Vercel deployment is READY at
`dpl_7Ws1oFJj3jMLcqqM9D7RNGeFBu5T`, created 2026-12-28 17:59 local; latest
Staging deployment is `dpl_8uNegzMjBpiA5G1JDQiLMgEd82M7`. Deployment metadata
does not expose a source commit, so parity of Production source with the
Staging legacy-delete patch is not proven. Prove parity or deploy tested source
with writes paused before cutover.

Status: **STAGING CUTOVER/ROLLBACK REHEARSAL — PASS; FLUTTER/BACKEND REGRESSION —
PASS; PRODUCTION CUTOVER — BLOCKED pending authenticated old-Tenant UI/SDK
privacy check and Production Backend source parity.**

## Staging credentials and Production cutover — 2026-12-29

### Staging-only test login

- The four demo accounts (Owner, Manager, historical Tenant, replacement
  Tenant) had their Authentication passwords updated on `rentflow-staging-2026`
  only. Their Firebase UIDs and business records were retained. The staging
  Auth/Users/AuthUidMappings/Tenants relationships were checked before and
  after the Auth-only password updates.
- `.env.staging.test` is ignored by Git and has filesystem mode `0600`. The
  runner `scripts/run_staging_integration_test.js` consumes it only after
  validating the Staging project/environment and passes a short-lived,
  permission-restricted Dart defines file to Flutter. It removes the temporary
  file and redacts the configured password from captured output. No password is
  embedded in Dart/JavaScript source or in a Production build.
- The requested common demo password is intentionally not repeated in this
  checkpoint. This file is a local Staging test secret, not a Production
  credential. The Auth integration tests use Firebase Authentication against
  Staging and the real AppRouter.

### Acceptance and regressions

- Owner invoice issuance and payment acceptance passed on iPhone 17 Pro; Tenant
  receipt/read and payment-state acceptance passed on iPhone 17. The actual
  replacement-Tenant invoice and its details were verified to exist and be
  readable by the replacement account; the historical Tenant was denied list
  and direct reads of the replacement Tenant's profile, contract, invoice and
  details, while retaining access to their own historical contract/invoices.
- Manager invoice access and deletion denial passed. Owner invoice deletion
  through the live Staging UI passed; Admin SDK then verified deletion audit,
  detail cleanup, and summary consistency.
- Staging cutover rehearsal passed: API write pause, backup/checksum, migration,
  Rules verification, API re-enable and a real Hybrid write were exercised.
  Pre-write rollback passed. Post-write rollback was correctly refused; the
  transaction and summary were preserved and verified, and Staging continued
  through fix-forward. This is the safe recovery mode after a Hybrid write.
- Final local Flutter suite: **165/165 PASS**; Backend Emulator suite:
  **33/33 PASS**; Rules candidate regression: **124/124 PASS** across the
  intended Emulator project/flag groups; `flutter analyze` and
  `git diff --check` **PASS**. The Rules candidate SHA-256 is
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.

### Production cutover evidence

- The fresh Production Rules baseline was ruleset
  `bb41d819-6896-4341-a6c3-d435f5fdf8c8`, SHA-256
  `723c5a8481e4dbb7eb4ebd1999be4d44d0b797d0bb2021cec3d7661100b1672c`.
  Its byte-for-byte backup is
  `docs/firebase/backups/rentflow-2026-bb41d819-6896-4341-a6c3-d435f5fdf8c8-20261229T042116Z.rules`;
  its hash was verified against the baseline.
- The Production data backup is
  `docs/firebase/backups/rentflow-2026-migration-data-20261229T042551Z.json`,
  mode `0600`, SHA-256
  `4c579f2dde058622aff2a09b9cc3e96c5d1000bc5214792c0d863fe1cf80e455`.
  Its `.sha256` sidecar was checked before migration. No test business data was
  written to Production.
- Fresh dry-run under the write freeze found 4/4 valid contracts, 2 invoices,
  2 payment records, no orphan billing records, no unpaid invoices and no
  outstanding amount. Migration created and verified **4 ContractBillingSummaries**.
  Post-migration totals remained 10,998,851 VND invoiced, 10,998,851 VND paid,
  0 outstanding, 0 unpaid invoices and 0 active migration locks.
- Rules API readback confirmed active ruleset
  `5698fbea-3690-44bc-9673-8af57077fa49`, SHA-256
  `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
- The production Vercel Backend source manifest SHA-256 was
  `e587b2e4083116065507e700e0cb0f5fd612bc50e022fe762555d9d239d9816a`.
  Deployment `dpl_3tSxAaidpS5u6aZsGv4gBEqSaraS` is READY; production readiness
  reported Firestore ready and API writes enabled. The deployment uses the
  existing Production WIF/project configuration; no Staging credentials were
  copied to Production.
- Production Flutter debug Simulator builds use the Production Firebase/API
  defines and were installed/launched on iPhone 17 Pro and iPhone 17 at the
  login screen. No Production account was used and no business mutation was
  performed from these devices.

### Recovery boundary and remaining operational limits

- Before the first Hybrid write, a coordinated freeze and verified backup can
  support a controlled rollback. After a Hybrid write, restoring legacy Rules
  or overwriting the backup is unsafe. Pause Backend writes, retain Hybrid
  Rules, reconcile and roll forward; do not erase summaries or new ledger rows.
- Existing app binaries that still write billing directly are denied by the
  Hybrid Rules. Users must receive and run a compatible Flutter build before
  relying on those workflows. The two local Simulator builds were launched,
  but no App Store release/distribution was performed.
- Production authenticated Owner/Tenant UI acceptance was not run because no
  Production credentials or real-user test authorization were supplied. The
  deployment was verified through Rules API, backend readiness, migration
  audit, and no-write connectivity checks only. Do not describe that as a
  signed-in Production business-flow test.
- Keep Staging test credentials restricted to `.env.staging.test`; never copy
  them to Production. Do not commit or push the workspace.

Status: **HYBRID BACKEND + CONTRACT BILLING SUMMARIES + FIRESTORE RULES —
DEPLOYED AND VERIFIED; STAGING CROSS-ROLE ACCEPTANCE — PASS; PRODUCTION
AUTHENTICATED UI ACCEPTANCE / CLIENT DISTRIBUTION — NOT PERFORMED.**

## Flutter Production defaults — 2026-12-29

- With no `dart-define`, the app now selects Production, enables
  `CONTRACT_BILLING_SUMMARIES` and `HYBRID_BILLING_API`, and uses
  `https://rentflow-backend-production.vercel.app`.
- Staging and Emulator retain independent defaults (both Hybrid flags false,
  no implicit API URL). Staging is limited to its hosted Backend or localhost;
  Emulator is limited to local hosts. Startup rejects an unapproved Backend
  host in either environment. Explicit per-environment dart-defines remain
  supported.
- The Owner contract detail button now checks Hybrid configuration rather than
  assuming termination is Emulator-only. The Backend remains fail-closed; no
  Firestore write fallback was added.
- Added `docs/testing/flutter-environments.md` with launch commands for the
  Production default, Staging and Emulator.
- Configuration matrix passed for Production defaults, Staging defaults,
  Emulator defaults, explicit Staging Hybrid settings, rejection of a Staging
  Production URL, and explicit Production overrides. Full Flutter suite:
  **166/166 PASS**; `flutter analyze` and `git diff --check` **PASS**. A
  no-define iOS Simulator debug build completed successfully.
- No migration or Firebase/Backend deployment was repeated.
