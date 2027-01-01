# Production authentication stabilization — 2026-12-29

## Root cause

- Vercel Production request to `GET /api/contracts/:id/termination-preview`
  returned HTTP 503 with Firebase Admin code `auth/insufficient-permission`.
- `verifyIdToken(token, true)` verifies the JWT and checks revocation by reading
  the Firebase Authentication user record. The Production WIF service account
  had `roles/datastore.user` but no `firebaseauth.users.get` permission.
- Staging worked because its separate WIF service account already had the
  project custom role `rentflowAuthTokenVerifier` with
  `firebaseauth.users.get` and `resourcemanager.projects.get`.
- Project/WIF checks matched: Firebase Production project `rentflow-2026`,
  project number `867280402436`, active WIF pool `vercel-production`, and the
  Production Vercel principal bound to
  `rentflow-api-production@rentflow-2026.iam.gserviceaccount.com`.

## Remediation

- Created `projects/rentflow-2026/roles/rentflowAuthTokenVerifier` with only
  `firebaseauth.users.get` and `resourcemanager.projects.get`.
- Bound it only to
  `serviceAccount:rentflow-api-production@rentflow-2026.iam.gserviceaccount.com`.
- Kept the existing `roles/datastore.user`, WIF trust binding and
  `verifyIdToken(token, true)` unchanged. No service-account key was created.
- Updated `backend/src/middlewares/auth.middleware.js` so known invalid,
  expired and revoked tokens remain HTTP 401, while Firebase/IAM verification
  failures return HTTP 503 and log only a sanitized Firebase error code.
- Updated the Flutter termination API data source to force-refresh and retry a
  rejected token once for GET requests only. Mutating requests are not retried.

## Production evidence

- Diagnostic Backend deployment: `dpl_4og9gLipp64fpqU2zsVhjb8WGwpp`, Ready.
- Before IAM remediation, Vercel logged request `td5mr-1798527098630-8fac4acd530c`
  as HTTP 503 / `auth/insufficient-permission`.
- After IAM remediation, Flutter-generated `GET /api/contracts/.../termination-preview`
  request `h9j79-1798527449283-5139201bb18d` returned HTTP 200. No token,
  user profile or invoice values were logged.
- Production readiness remained HTTP 200. No invoice, payment, contract or
  other business mutation was executed in Production.
- `/api/auth/me` was not separately invoked by Flutter during this check. It
  uses the same `authenticate` and `loadBusinessUser` middleware as the
  successful termination-preview route; its direct Production response remains
  unobserved.

## Regression evidence

- Backend Emulator suite: 36/36 PASS. Final rerun used the checked-in Hybrid
  Rules Emulator config with the already-running Firestore Emulator
  (`demo-rentflow`, port 8299) and a temporary Auth Emulator (port 9299):
  `firebase emulators:exec --config firebase.hybrid-contract-termination.emulator.json --project demo-rentflow --only auth 'cd backend && FIREBASE_PROJECT_ID=demo-rentflow FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9299 FIRESTORE_EMULATOR_HOST=127.0.0.1:8299 npm test'`.
- Flutter suite: 168/168 PASS.
- Contract termination API token refresh tests: 2/2 PASS.
- Staging AppRouter termination-preview: 1/1 PASS against Firebase Staging and
  HTTPS Staging Backend.
- `flutter analyze`: PASS.
- `git diff --check`: PASS.
- No Firestore Rules or ContractBillingSummaries changes were made.

## Final stabilization pass

- Re-ran Flutter tests: **168/168 PASS**.
- Re-ran Backend API, authorization, billing, payment, invoice deletion,
  termination, runtime, and WIF tests against the `demo-rentflow` emulators:
  **36/36 PASS**.
- `flutter analyze`: PASS; `git diff --check`: PASS.
- No Production business write was made. The active Firestore Rules and
  ContractBillingSummaries were not changed.
- The production Owner preview request after the IAM fix is direct evidence
  for the common `authenticate` + `loadBusinessUser` chain used by
  `/api/auth/me`, `/api/billing/*`, and `/api/contracts/*`. It is not evidence
  that each billing operation itself was invoked on Production.

## Remaining verification note

All Hybrid API route groups use the shared authentication middleware. The live
Production termination-preview request proves Firebase token verification and
business-user resolution work for the Owner session. Billing issue, invoice
delete and cash-payment mutations were not exercised against Production; their
behavior remains covered by Backend Emulator tests and existing Staging
acceptance only.

`GET /api/auth/me` was not directly called in the final Production session.
It uses the same authentication and business-profile middleware as the
successful preview. Production billing writes and mutations remain deliberately
unexecuted; no claim is made that they were live-tested against Production.
