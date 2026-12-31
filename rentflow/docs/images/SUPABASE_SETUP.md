# RentFlow private image storage setup (not deployed)

## Current state

RentFlow has local image picking/previews, but no configured storage provider. `PropertyImageRepository` is an interface only. Property images are preview-only; room forms do not persist images; Firestore maintenance submission rejects local paths; Tenant avatar editing is disabled in the Firestore repository. Do not report an image as saved until this integration is configured and verified.

The Production Firestore baseline was read directly from Rules API on 2026-12-18:

- Project: `rentflow-2026`
- Ruleset: `dcdebdfa-a5aa-41aa-821b-ee979ae966f2`
- SHA-256: `c1703616a4e24e67a96eb788887aee54403b8d87882bed8209320b74194d9874`
- Verified local backup: `docs/firebase/backups/firestore-production-dcdebdfa-a5aa-41aa-821b-ee979ae966f2-image-storage-review.rules`

No Firestore Rules were changed or deployed for image storage.

## Prepared backend boundary

`supabase/functions/rentflow-image-gateway/index.ts` is a private-storage gateway scaffold. It verifies Firebase ID tokens itself, checks resource access by calling Firestore REST with the user's Firebase token (therefore Firestore Rules remain in force), and uses the Supabase server key only inside the Edge Function for private upload and five-minute signed reads. The Flutter app must never receive the server key.

`supabase/config.toml` disables Supabase's default JWT gate for this one function because its handler verifies Firebase's issuer, audience, signature, expiry and UID. Do not expose the bucket through direct client Storage calls or add permissive Storage RLS policies.

The app has not yet been wired to this scaffold. Firestore currently does not accept the proposed image-reference fields, and the image fields are inconsistent across Property, Room, Tenant profile, and Maintenance. The final schema and matching Rules tests must be completed before enabling uploads.

## Required setup in Supabase Dashboard

1. Create or select a Supabase project on the **Free** plan. Keep the project reference, project URL, and publishable key. Do not send the secret/service-role key in chat.
2. In Storage, create a **private** bucket named `rentflow-images`. Set the allowed MIME types to `image/jpeg`, `image/png`, and `image/webp`, and maximum object size to `307200` bytes. Do not enable public access.
3. Do not create client Storage policies. All file reads/writes must go through the gateway, whose service key is held by Supabase and whose Firebase authorization checks are in code.
4. In Edge Function secrets, set `FIREBASE_PROJECT_ID=rentflow-2026`, `FIRESTORE_PROJECT_ID=rentflow-2026`, and `IMAGE_BUCKET=rentflow-images`. Supabase provides `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions; keep those server-side.
5. Provide the project URL, project reference, and publishable key as Flutter build-time values only. The publishable key is not a secret; never add the service-role key or Firebase Admin credentials to Flutter.

Supabase's hosted Firebase Third-Party Auth integration is another supported route, but it expects Firebase JWTs to carry `role: authenticated` for Storage's `authenticated` database role. RentFlow does not currently assign that claim in its client code. The prepared gateway avoids introducing a second login or silently adding Firebase Admin/custom-claim infrastructure. Do not switch to direct Storage access without a verified claim rollout and equivalent RLS tests.

## Deploy the prepared gateway after setup

Install the Supabase CLI, authenticate to the chosen Supabase project, then from the repository root:

```sh
supabase login
supabase link --project-ref YOUR_SUPABASE_PROJECT_REF
supabase functions deploy rentflow-image-gateway --no-verify-jwt
```

The function verifies Firebase ID tokens itself. Do not deploy it until the resource checks and Firestore schema/rules tests for all four categories have been completed.

## Firestore schema and app integration still required

Use object paths, never local device paths or base64 in Firestore. The proposed fields are not live yet:

- `Properties.image_urls`: up to five private object paths.
- `Rooms.image_urls`: up to five private object paths.
- `Users.avatar_object_path`: one private object path.
- `MaintenanceRequests.image_urls`: up to three private object paths; Owner/Tenant continue to reference the same request.

Before changing those fields, align Property/Room/Users/Tenant profile and Maintenance models, repositories, cubit loading states, upload-before-reference updates, cleanup-after-failed-write handling, and Firestore Rules. Tenant image viewing must be authorized from an active linked contract; Owner viewing must be authorized from ownership. The function must return short-lived signed URLs only after a Firestore read as that Firebase user succeeds. Never persist signed URLs as the canonical reference.

Then add Storage gateway tests for bad/expired/foreign Firebase tokens, Owner cross-property access, Tenant cross-contract access, max counts, content spoofing, retry/idempotency, orphan cleanup and image replacement. Deploy a Firestore Rules proposal only after it passes the complete existing Rules regression and the new tests; use the verified backup above for rollback planning.

## Free-plan limits

Supabase's current Free plan lists 1 GB Storage, 5 GB egress (split into cached/uncached quotas), and 500,000 Edge Function invocations. Free projects pause after one week of inactivity. Monitor those quotas before production use; image transformations are not included on Free, so compress on device.
