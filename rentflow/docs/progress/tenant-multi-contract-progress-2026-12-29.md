# Tenant multi-contract progress — 2026-12-29

## Scope and data model

- The existing invitation flow remains the only way to link a rental profile:
  Owner creates a one-use invitation, Tenant requests a link, Owner approves.
- `AuthUidMappings/{Firebase UID}` resolves a `Users/{document ID}`. Each
  Owner-scoped `Tenants/{tenant ID}` keeps its own link and Owner identity;
  each `Contracts/{contract ID}` references that Tenant profile. The change
  adds no collection or data migration.
- Repository review found Tenant account, contract, invoice, maintenance and
  notification reads already iterate linked Tenant profiles and preserve
  Owner/profile scope. The contract list retains active and ended records.

## Implementation

- Dashboard repository now returns all effective dashboard contexts instead of
  discarding all but the first. Dashboard state allows selecting an active
  contract context.
- Dashboard with linked profiles and no effective contract now shows
  “Liên kết hợp đồng mới” and “Xem lịch sử hợp đồng”. An unlinked account
  keeps its existing invitation action.
- Contract tab always exposes “Liên kết hợp đồng mới”, including while active
  contracts exist. The invitation screen explains that multiple Owner profiles
  can be linked and still requires explicit invitation approval.
- No Firestore Rules or Backend changes were required.

## Validation

- Dashboard Cubit tests cover multiple active contexts, switching to a second
  Owner, linked-without-active state and unlinked state.
- Widget tests cover the no-active actions and active-contract selection.
- Tenant Linking Rules suite against the current Hybrid candidate: **8/8 PASS**.
  Coverage includes a linked/ended old contract, another profile for the same
  Owner, and a profile for another Owner; all three remain listed/readable to
  that Tenant account.
- Tenant Linking AppRouter integration on iPhone 17 uses `demo-rentflow` Auth
  and Firestore emulators: **4/4 PASS**. The first run found one assertion
  still targeting the removed app-bar icon; it was updated to assert the new
  visible link button. The end-to-end AppRouter case now links a second profile
  for the same Owner and a third profile for another Owner, retains the ended
  contract, reads three active dashboard contexts from Firestore, and switches
  the UI to the other Owner's active room. The Hợp đồng tab then shows all four
  contracts (three active and one ended) and continues to show the link action.
- Targeted dashboard Cubit and widget tests: **5/5 PASS**.
- Full Flutter suite: **173/173 PASS**. Targeted tests were rerun after their
  final cleanup and again passed **5/5**.
- `flutter analyze`: PASS; `git diff --check`: PASS.

The integration run uses `demo-rentflow`, Auth Emulator at `127.0.0.1:9799`,
Firestore Emulator at `127.0.0.1:8789`, and the current Hybrid contract
termination Rules candidate. It does not use Staging or Production.

## Production/data status

- No Production data, Rules, or Backend was changed.
- No migration or deployment was run.
- Existing history is retained; no automatic matching by phone or email was
  introduced.
