# RentFlow contract termination demo (Firebase Emulator)

This guide uses only the Auth and Firestore emulators. It does not contact or
write to Firebase Production. The seeded accounts use the reserved
`example.invalid` domain and are demo credentials, not real accounts.

## Start the emulators

From the repository root, keep this running in Terminal 1:

```sh
firebase emulators:start \
  --project demo-rentflow \
  --config firebase.contract-termination.emulator.json \
  --only auth,firestore
```

Auth listens on `127.0.0.1:9199`; Firestore listens on `127.0.0.1:8099`.
This config loads `firestore.contract-termination.proposed.rules`, which is a
local Emulator candidate and is not deployed to Production. For the Hybrid
variant that denies direct Client SDK contract termination, use the separate
configuration described below instead.

## Seed or reset the demo fixtures

In Terminal 2, run after both emulators report ready:

```sh
GCLOUD_PROJECT=demo-rentflow \
FIRESTORE_EMULATOR_HOST=127.0.0.1:8099 \
FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9199 \
node scripts/seed_contract_termination_emulator_demo.js
```

Start the Hybrid API in a separate terminal. It is guarded to accept only the
`demo-rentflow` project and emulator hosts:

```sh
cd backend
FIREBASE_PROJECT_ID=demo-rentflow \
FIRESTORE_EMULATOR_HOST=127.0.0.1:8099 \
FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9199 \
npm start
```

Check `http://127.0.0.1:3000/api/health` and
`http://127.0.0.1:3000/api/health/firebase`. The API is needed for the
termination preview and submit flow; a Flutter-only launch without this
process must show an API connection error and must not fall back to a direct
Firestore termination write.

The seed is idempotent and restores three active contract scenarios:

| Room | Contract | Fixture | Demo use |
| --- | --- | --- | --- |
| D01 | `demo-termination-no-invoice-contract` | No invoice; initialized zero-balance summary | Terminate with “không tạo hóa đơn” and settle the deposit |
| D02 | `demo-termination-unpaid-contract` | One unpaid December 2026 invoice | Verify termination is blocked while a balance remains |
| D03 | `demo-termination-paid-source-contract` | One paid December 2026 invoice | Verify history remains visible and termination can proceed after review |

Accounts:

- Owner: `demo-termination-owner@example.invalid`
- Tenant: `demo-termination-tenant@example.invalid`
- Password for both: `Demo-only-RentFlow-42!`

The Owner and Tenant share the same linked Tenant profile. After terminating
D01 in the Owner app, open the Tenant **Hợp đồng** tab to inspect the ended
contract and settlement history. Re-run the seed command to restore the three
contracts to their starting demo state.

## Run Owner and Tenant apps

Use the same emulator defines for both apps. Run these commands from Terminal 3
and Terminal 4 respectively; keep the emulators running.

In VS Code, select **RentFlow (Emulator, Contract Termination Demo)** in the
Run and Debug configuration dropdown before starting either Simulator. This is
the first profile in the workspace config. The **RentFlow (Production,
Contract Locks)** profile intentionally does not set the Emulator or summary
flags. If VS Code retains the old selected profile, select the Emulator profile
explicitly before pressing Run.

Owner on iPhone 17 Pro:

```sh
flutter run -d 559F6EF0-7989-4CFB-8989-47FAD550D1D6 \
  --dart-define=FIREBASE_EMULATORS=true \
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 \
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9199 \
  --dart-define=FIRESTORE_EMULATOR_PORT=8099 \
  --dart-define=API_BASE_URL=http://127.0.0.1:3000 \
  --dart-define=CONTRACT_ROOM_LOCKS=true \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true
```

Tenant on iPhone 17:

```sh
flutter run -d C26D1802-1BC1-420D-A8FD-DED852E4E4BB \
  --dart-define=FIREBASE_EMULATORS=true \
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 \
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9199 \
  --dart-define=FIRESTORE_EMULATOR_PORT=8099 \
  --dart-define=API_BASE_URL=http://127.0.0.1:3000 \
  --dart-define=CONTRACT_ROOM_LOCKS=true \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true
```

For Emulator runs, both Hybrid switches default to `false`; the commands above
enable them explicitly and point to the local Backend. A normal `flutter run`
without Emulator defines now selects the deployed Production project, enables
both Hybrid switches and uses the Production Backend URL. To select Staging,
pass `--dart-define=FIREBASE_ENV=staging`; Staging starts with the Hybrid
switches off and no implicit Backend URL.

## Verify the Hybrid Rules variant

The Hybrid variant uses separate ports so it cannot silently replace the
ordinary contract-demo Rules process. Start another Emulator process with:

```sh
firebase emulators:start \
  --project demo-rentflow \
  --config firebase.hybrid-contract-termination.emulator.json \
  --only auth,firestore
```

It listens on Auth `127.0.0.1:9299` and Firestore `127.0.0.1:8299`. Start the
Backend against those same ports:

```sh
cd backend
FIREBASE_PROJECT_ID=demo-rentflow \
FIRESTORE_EMULATOR_HOST=127.0.0.1:8299 \
FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9299 \
npm start
```

Use the same values for the Flutter defines:
`FIREBASE_AUTH_EMULATOR_PORT=9299` and `FIRESTORE_EMULATOR_PORT=8299`, plus
`FIREBASE_EMULATORS=true`, `CONTRACT_BILLING_SUMMARIES=true`, and
`API_BASE_URL=http://127.0.0.1:3000`. The separate Rules suite
`integration_test/contract_termination_rules_test.js` verifies that direct
Client SDK termination is denied while the Backend API path is tested
separately. The Hybrid candidate is Emulator-only and is not deployable under
the current 256,000-byte executable ceiling.

## Integration checks

The Owner termination UI integration can be run on iPhone 17 Pro:

```sh
flutter test integration_test/contract_firestore_emulator_test.dart \
  -d 559F6EF0-7989-4CFB-8989-47FAD550D1D6 \
  --dart-define=FIREBASE_EMULATORS=true \
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 \
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9199 \
  --dart-define=FIRESTORE_EMULATOR_PORT=8099 \
  --dart-define=API_BASE_URL=http://127.0.0.1:3000 \
  --dart-define=CONTRACT_ROOM_LOCKS=true \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true \
  --reporter expanded
```

Tenant invoice-reading AppRouter integration can be run on iPhone 17 with the
same defines, replacing the test file and device ID:

```sh
flutter test integration_test/tenant_invoice_firestore_emulator_test.dart \
  -d C26D1802-1BC1-420D-A8FD-DED852E4E4BB \
  --dart-define=FIREBASE_EMULATORS=true \
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 \
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9199 \
  --dart-define=FIRESTORE_EMULATOR_PORT=8099 \
  --dart-define=CONTRACT_ROOM_LOCKS=true \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true \
  --reporter expanded
```

The Owner termination integration validates the Owner action through the real
AppRouter and Emulator. The Tenant integration validates Tenant invoice access;
it is not a paired live-session test of the exact contract terminated by the
Owner test. For a paired manual demo, run both apps against the seeded data and
then inspect D01 in the Tenant **Hợp đồng** tab after termination.

## Production boundary

- Do not run the seed script against a non-demo project; it has an explicit
  `demo-rentflow` and emulator-host guard.
- Production Rules, candidate Rules, and backups are unchanged by this guide.
- Emulator commands must set `FIREBASE_EMULATORS=true` and use the matching
  local Backend URL. Never pass the Production Backend URL to Staging or
  Emulator; startup rejects that route. Production defaults are selected only
  when Emulator mode is off and `FIREBASE_ENV` is `production` (the default).
