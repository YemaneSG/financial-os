# Execution Packet — Premium Mobile Receipt Capture Adapter

**Status:** Owner approved and in progress
**Packet owner:** Yemane
**Operating/integration lead:** Codex
**Date:** August 16, 2026
**Working branch:** `codex/premium-mobile-bootstrap`

## Outcome

The owner can select or photograph one or more receipt images in the premium
Angular application, review the draft, submit it through the existing receipt
API, receive the existing durable acknowledgement, and see recent processing
status without leaving the premium experience.

## Scope

- Add a premium `Capture` experience under `apps/mobile/`.
- Reuse the existing Firebase owner session and the frozen receipt HTTP contract.
- Preserve the proven create -> direct signed upload -> finalize sequence.
- Support 1–10 ordered JPEG, PNG, HEIC/HEIF, or WebP images, including the
  extension fallback required when Safari omits `File.type`.
- Display recent receipts and explicit processing/verification states from the
  existing owner-scoped list endpoint.
- Add only private runtime configuration needed to identify the receipt API.

## Non-goals

- No receipt API, schema, migration, storage, extraction, or production-data
  change.
- No Supabase copy or cache of receipt images, text, signed capabilities, or
  structured receipt content.
- No manual transactions, matching, Plaid ingestion, deployment, or live bank
  data in this slice.
- No claim of native production readiness until exact mobile origins, Firebase
  sign-in return, CORS, and real-device capture are verified.

## Security and durability contract

- Every API request uses the current Firebase ID token and remains owner-only.
- `client_submission_key` is generated with `crypto.randomUUID()` before create.
- Signed upload URLs exist only in memory for the immediate PUT and are never
  logged or persisted.
- The UI may say `Saved` only after the finalize response includes the durable
  acknowledgement.
- Draft object URLs are revoked when images are removed or the draft is cleared.
- Receipt evidence remains authoritative in private Cloud Storage and receipt
  metadata remains authoritative in the existing PostgreSQL database.

## Acceptance evidence

1. Premium capture screen supports camera and library selection, ordered preview,
   removal, HEIC fallback, limits, progress, retry-safe submit, and clear reset.
2. The adapter calls only existing receipt contract routes and preserves signed
   upload headers.
3. Recent receipt status renders from the existing list response with honest
   loading, unauthenticated, unavailable, empty, and error states.
4. Mobile lint, type check, unit tests, production build, and privacy scans pass.
5. Existing receipt-product paths are unchanged.

## Approval

The owner approved this bounded implementation by directing the operating lead
to proceed with premium receipt capture and a visible data/status view on
August 16, 2026, with a 30-minute stop-and-report timebox.
