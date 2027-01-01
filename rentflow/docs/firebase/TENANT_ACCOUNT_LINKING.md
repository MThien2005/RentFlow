# Tenant account linking

## Data model

- `Users/{user_document_id}` remains the account profile; `AuthUidMappings/{firebase_uid}` remains the verified UID mapping.
- Creating a Tenant account creates only `Users`, `AuthUidMappings`, and `AuthEmailReservations`. It does not create a `Tenants` document.
- `Tenants/{tenant_id}` remains an owner-scoped rental profile. `tenant_id` and the document ID are unchanged, so Contract and Invoice references remain intact. New profiles have `user_id: null`, `link_status: UNLINKED`, `linked_at: null`, and `linked_by: null`.
- Owner invitations live in `TenantLinkInvitations/{sha256(code)}`. The raw 256-bit base64url code is shown once to the Owner and is never persisted. Invitations expire after seven days by Rules time checks and transition from `PENDING` to `USED` or `CANCELLED`.
- Tenant requests are subdocuments at `TenantLinkInvitations/{hash}/requests/{firebase_uid}`. A request shares the verified account name and email with the inviting Owner for identity confirmation.
- Approval atomically sets `Tenants.user_id` to the mapped `Users` document ID, `link_status` to `LINKED`, and adds the invitation audit reference plus timestamps. It also approves the request and consumes the invitation in the same transaction.
- Tenant contract reads require an active Tenant account and a matching linked `Tenants` row. Owner access remains scoped to their own records.

## Production rollout

Existing Production documents were development test data. Tenant documents were not migrated, merged, backfilled, or deleted. New application writes use the schema described above.

On 2026-12-03, the active Production Rules were verified against the persistent pre-deploy snapshot at `docs/firebase/backups/firestore-production-after-contract-final-2026-12-03.rules` (SHA-256 `648ee7e6cb8ac5f31b9b5272b302258af23861f782a14d754e07ab0b387ad291`). Emulator regressions passed 47/47 against the tested proposal before rollout.

The Tenant Linking Rules were deployed to `rentflow-2026` on 2026-12-03 with a Rules-only deployment. The active release is `projects/rentflow-2026/releases/cloud.firestore`, ruleset `projects/rentflow-2026/rulesets/05c7ca9d-a4e1-4b22-a381-d78a7a9a6f98`, SHA-256 `f13a53eecfec06e7cbac0d31277f243698e42b59077e34604dc2995d6341c5fa`. The active Production Rules were read back through the Firebase Rules API and matched the tested proposal. A durable post-deploy snapshot is stored at `docs/firebase/backups/firestore-production-after-tenant-link-2026-12-03.rules` with its metadata JSON alongside it.

## Deploy/rollback notes

The tested Rules file is `firestore.contract-owner.proposed.rules`. Emulator tests select it through `firebase.tenant-link.emulator.json`; the Rules-only Production deployment config is `firebase.contract-owner.production.json`. No Production documents were changed. Keep rollback conditional: if an account link is approved, restoring Rules without Tenant reads would cut off that Tenant's contract access. Preserve the active Rules or prepare a data-aware rollback before changing linked data.

The implementation requires no Functions, Blaze billing, or server-side plaintext invitation store. Firestore Rules enforce the Owner approval and single-use transaction; random invitation codes are bearer credentials and should be sent directly to the intended Tenant.

## Tenant contract display: minimum additional access

The current Rules permit a Tenant to read only their linked rental profiles and
matching contracts. They do not permit Tenant reads of `Rooms`, `Properties`,
other Owners' `Users`, or invoices. The contract UI therefore marks room,
property, address, Owner name, and payment status unavailable.

A future Rules proposal should grant only document `get`, never unrestricted
`list` or writes, after proving that the requested data belongs to a contract
whose Tenant profile is linked to the authenticated account and whose Owner
matches. A current Room may be verifiable through its lock and matching
contract, but this cannot cover ended contracts after the lock moves. Property
and Owner document paths do not identify a contract, and granting whole
`Users` documents would expose unrelated account fields. A minimal
contract-scoped, privacy-reviewed read projection or trusted access mapping
would be needed for those fields and historical contracts; its creation,
revocation, integrity, and Spark-compatible operation must be designed and
tested before any Rule is changed. No such schema or permission is deployed
by this change.
