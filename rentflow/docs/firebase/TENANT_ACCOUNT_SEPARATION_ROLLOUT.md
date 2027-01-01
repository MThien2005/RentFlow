# Tenant account separation: verification and rollout

The verified Production baseline is Firestore ruleset
`c6f5d5cf-abbe-41ce-9656-b8907e6fd8d7`, SHA-256
`f56a3b5a49c458d8f364ad1958205b6608731fe73399f38ebfccd8070896fd9b`.
The backup and release metadata are in `backups/` under the
`firestore-production-before-tenant-account-separation-c6f5d5cf-abbe-41ce-9656-b8907e6fd8d7`
prefix. The proposal SHA-256 is
`9c4d280933887d75fe2ab46153317394c49852b0988f9041149b4059fd869d78`.
These files are preparation only, not deployment approval.

Immediately before any authorized deployment, reread the active release from
the Firebase Rules API and compare both the ruleset name and source hash with
the backup. Stop if either changed, if tests fail, or if concurrent edits make
the tested proposal differ. Deploy only the intended Firestore rules:

```sh
firebase deploy --project rentflow-2026 --only firestore:rules --config firebase.tenant-account-separation.production.json
```

Rollback is conditional, not automatic. The prior Rules assume a linked
`Tenants.user_id` equals Firebase UID when approving a new link. Before
rollback, stop new approvals, evaluate links approved with a distinct Users
document ID, preserve all data, and review client compatibility and access.
After separate authorization and baseline verification:

```sh
firebase deploy --project rentflow-2026 --only firestore:rules --config firebase.tenant-account-separation.rollback.production.json
```

After any deployment or rollback, reread the active Rules release and source
hash. Neither command changes or repairs existing documents.

## Legacy registration profiles: dry-run plan

No Production inventory is performed by this document. An authorized operator
must obtain read-only IAM access to the full database, not just Owner-scoped
client Rules. Use a consistent read-only snapshot/export or a documented
read-time, account for pagination, incomplete indexes and concurrent writers,
and perform the procedure first on an isolated emulator copy. Do not retain or
print names, phone numbers, emails, CCCD or raw documents in the report.

1. Inventory `Tenants`, `Users` and `AuthUidMappings`. Flag only *candidates*
   matching the old registration shape (including absent `owner_id`, legacy
   `PENDING` status and account mapping); do not infer ownership or merge by
   name, email or phone. Record both document ID and `tenant_id` because they
   may differ, and verify mapping by `user_document_id`, `user_id` and UID.
2. Check both document ID and business `tenant_id` against every known reference:
   `Contracts.tenant_id` and `representative_tenant_id`,
   `ContractMembers.tenant_id`, `Invoices.tenant_id`,
   `InvoiceDetails.tenant_id`, `MaintenanceRequests.tenant_id`,
   `OwnerTenantPhoneIndexes/{owner}/phones/*.tenant_id`, and
   `TenantLinkInvitations.tenant_id` including invitation requests and status.
   Audit schema and writers for additional fields, collections and legacy
   references before claiming coverage. Include existing linked profiles,
   missing fields, malformed values and ambiguous identifiers.
3. Classify candidates as referenced, ambiguous/incomplete, or no known
   references *at the snapshot time*. Errors, missing permissions or unknown
   schemas make a candidate ambiguous; do not treat them as absent references.
   Report counts and verification coverage only, with access-controlled
   evidence if manual review is authorized.
4. No category authorizes deletion, reassignment, merging or rewriting. Any
   eventual cleanup requires a separately approved data-aware design, verified
   backups, owner review, a writer freeze/recheck and rollback plan.
