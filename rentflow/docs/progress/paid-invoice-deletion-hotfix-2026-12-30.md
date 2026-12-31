# Paid Invoice Deletion Hotfix — 2026-12-30

## Result

Implemented and deployed the paid/partially-paid invoice cancellation fix.

- Staging Backend deployment: `dpl_75TtufKx9S7TP1iUQrq8RLFvBnGt`
- Production Backend deployment: `dpl_FqenD6ceDLRwvGfj3rVnxtzfGMf5`
- Production alias health and readiness: HTTP 200, environment `production`, Firestore ready, writes enabled.
- No Firestore Rules or Production business data changed.
- Backend source manifest SHA-256: `aa1b5d8cbfe8125e6d9c1974ebf543fe1cb4f08ff34874f75b9e564e481535e8`

## Root cause

The exact old message, “Chỉ có thể xóa hóa đơn chưa thanh toán và chưa có giao dịch”, is absent from the current workspace. The Production alias had been serving an older Backend deployment. The current workspace’s paid-cancellation implementation did not use that policy, but Staging acceptance exposed a related integrity mismatch: issuance wrote normalized `InvoiceDetails` without `room_id`, while cancellation required the detail room to equal the invoice room. The cancellation transaction therefore failed closed with `INVOICE_DETAILS_INVALID`.

## Changes

- New invoice detail writes now snapshot the authoritative invoice `room_id`.
- Cancellation accepts older detail documents whose `room_id` is absent, while still rejecting an explicitly mismatched room and validating invoice, Owner, contract, property, Tenant and amount relationships.
- Owner cancellation keeps the invoice as a `CANCELLED` tombstone when payment was received, keeps every PaymentTransaction, stores detail/payment/invoice snapshots in `InvoiceDeletionAudits`, writes the idempotency pointer, removes live InvoiceDetails and invoice notifications, and does not refund automatically.
- Summary count is decremented only for invoices with a remaining balance, avoiding a second decrement for fully paid invoices.
- Issuing again in a period with a cancelled invoice that retains money now fails with `CANCELLED_INVOICE_FUNDS_REQUIRE_RECONCILIATION`. This prevents collecting or counting the retained payment twice; it does not create a replacement invoice until the funds are reconciled.
- Renamed the route/controller handler to `deleteInvoice`; authorization remains Owner-only.

## Verification

- Backend Emulator suite: 56/56 PASS.
- Firestore Rules candidate regression: 128/128 PASS using `firebase.lifecycle-rules.emulator.json` with `CONTRACT_RULES=1 SERVICE_RULES=1` and sequential Node test execution. Rules were not edited.
- Flutter suite: 187/187 PASS.
- Staging AppRouter on iPhone 17 Pro using Firebase Staging and HTTPS Backend: PASS. It issued an invoice through the wizard, recorded two cash payments to fully paid, cancelled through the UI, verified the invoice tombstone and both retained transactions, called the HTTPS reissue path and received the reconciliation-specific 409 without changing the contract summary.
- `flutter analyze`: PASS.
- `git diff --check`: PASS.
- Staging catalog loading completed for the real fixture; the former apparent loading timeout was an obsolete test finder/period assumption, not a pending repository Future.

## Production boundary

Production was deployed only after Emulator and Staging checks. The live deployment is the Production Vercel project and the existing alias reports readiness. No paid invoice was deleted, no invoice was reissued, and no other business document was written or deleted on Production. Rules were unchanged, so no Rules deploy or migration was needed.
