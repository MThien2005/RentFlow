# Flutter environment launch guide

`FirebaseEnvironment` uses compile-time defines. With no defines, a normal
`flutter run` selects Firebase Production (`rentflow-2026`), enables
`CONTRACT_BILLING_SUMMARIES` and `HYBRID_BILLING_API`, and routes API writes to
`https://rentflow-backend-production.vercel.app`.

## Production (default)

```sh
flutter run -d <simulator-or-device-id>
```

The same selection can be written explicitly:

```sh
flutter run -d <simulator-or-device-id> \
  --dart-define=FIREBASE_ENV=production \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true \
  --dart-define=HYBRID_BILLING_API=true \
  --dart-define=API_BASE_URL=https://rentflow-backend-production.vercel.app
```

## Hosted Staging

Staging is isolated and defaults both Hybrid flags off with an empty Backend
URL. For an intentional Staging Hybrid test, pass Staging-specific values:

```sh
flutter run -d <simulator-or-device-id> \
  --dart-define=FIREBASE_ENV=staging \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true \
  --dart-define=HYBRID_BILLING_API=true \
  --dart-define=API_BASE_URL=https://rentflow-backend-staging.vercel.app
```

## Local Emulator

Emulator mode takes precedence for Firebase project selection and defaults the
Hybrid flags off and Backend URL empty. To run the Hybrid Emulator flow:

```sh
flutter run -d <simulator-or-device-id> \
  --dart-define=FIREBASE_EMULATORS=true \
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 \
  --dart-define=FIREBASE_AUTH_EMULATOR_PORT=9199 \
  --dart-define=FIRESTORE_EMULATOR_PORT=8099 \
  --dart-define=CONTRACT_BILLING_SUMMARIES=true \
  --dart-define=HYBRID_BILLING_API=true \
  --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

Startup rejects the Production Backend host when the selected environment is
Staging or Emulator, including when provided through `API_BASE_URL`. API
failures remain fail-closed: invoice, payment and termination repositories do
not fall back to direct Firestore writes.

## Environment configuration test

```sh
flutter test test/core/network/firebase_environment_test.dart
flutter test test/core/network/firebase_environment_test.dart \
  --dart-define=FIREBASE_ENV=staging
flutter test test/core/network/firebase_environment_test.dart \
  --dart-define=FIREBASE_EMULATORS=true
flutter test test/core/network/firebase_environment_test.dart \
  --dart-define=FIREBASE_ENV=staging \
  --dart-define=API_BASE_URL=https://rentflow-backend-production.vercel.app
```

The last invocation verifies that Staging refuses an accidental Production API
route. No credentials are needed for this configuration test.
