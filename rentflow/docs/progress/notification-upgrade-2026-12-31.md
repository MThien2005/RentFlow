# Notification upgrade checkpoint — 2026-12-31

## Checklist

- [x] Shared Owner, Manager and Tenant notification center with existing
  design, category filters and role-specific navigation.
- [x] Long-press selection, selected count, select/clear/cancel controls.
- [x] Selection limited to the visible category; changing category clears it.
- [x] Realtime arrivals do not become selected automatically.
- [x] Mark selected/all unread notifications read without confirmation.
- [x] Confirm selected/single/all notification deletion with visible count/scope.
- [x] Reuse recipient authorization and lifecycle hide API; no Rules weakening
  and no changes to business records.
- [x] Bounded retry-safe bulk operations with partial completion reporting.
- [x] Focused notification widget/page regression.
- [x] Live Staging Owner and Tenant AppRouter/HTTPS acceptance.
- [x] Live Staging acceptance for an isolated Manager created through Owner
  invitation and the existing Manager activation repository.
- [x] Manager assignment has one property and only `maintenance` permission.
- [x] Manager notification tabs, selection, bulk read/delete and unread badge
  accepted on AppRouter.
- [x] Cross-account notification read/update/hide denied for the Manager.
- [x] Owner revocation and post-revocation Backend/Firestore denial verified.
- [x] Isolated Staging Manager Auth account and fixture data cleaned; previous
  Manager assignment remains `REVOKED`.
- [x] Both Simulators relaunched with default Production configuration and
  visually verified with Owner (17 Pro) and Tenant (17) interfaces.

## Implementation

- `lib/features/notifications/presentation/widgets/notification_center.dart`
  owns shared category, selection and bulk-action UI.
- `lib/features/notifications/domain/repositories/notification_repository.dart`
  exposes bulk read/hide methods.
- `lib/features/notifications/data/repositories/firestore_notification_repository.dart`
  executes authorized per-item operations in bounded groups of ten and reports
  partial failures. Manager derived notice reads/hides remain scoped to that
  Manager and use existing markers/API.
- Owner, Manager and Tenant notification pages supply role-specific callbacks
  and existing bottom navigation.
- `lib/app/rentflow_app.dart` keeps the unavailable-repository implementation
  complete for error-state startup.
- Staging-only helpers are in `scripts/create_staging_notification_manager_auth.js`,
  `scripts/create_staging_manager_notification_fixture.js`,
  `scripts/run_staging_integration_test.js`, and
  `scripts/cleanup_staging_notification_manager.js`. The temporary private
  Manager password was removed from `.env.staging.test` during cleanup.

## Verification

- `flutter test test/features/notifications`: PASS, 7 tests.
- `flutter test`: PASS, 202/202 tests.
- AppRouter Owner invitation and Manager activation: PASS on iPhone 17 Pro.
- AppRouter Manager notification acceptance: PASS on iPhone 17 Pro, including
  tab switching, long press, select all, bulk mark-read, badge updates, bulk
  hide, and preservation of source maintenance requests.
- AppRouter Owner Manager revocation: PASS.
- Revoked Manager API status: 403; Firestore out-of-scope property read:
  `permission-denied`; PASS.
- Foreign Owner notification read/update/hide attempts by Manager: denied.
- Staging cleanup script: PASS; exact test account, invitation, mapping,
  assignment, read markers and synthetic fixtures removed. The old Manager's
  revoked assignment remained unchanged.
- `flutter analyze`: PASS, no issues.
- `git diff --check`: PASS.
- Both Production-default `flutter run` sessions are active. The iPhone 17 Pro
  runtime logged `rentflow-2026`; both authenticated Owner/Tenant screens were
  visually verified. No Vercel or Firebase Rules deployment was made because
  neither Backend nor Rules changed.

## Handoff

The notification UI upgrade and active Manager Staging acceptance are complete.
Both Simulators are left running the local Flutter app with default Production
configuration; this is not a store release or a new Backend/Rules deployment.
