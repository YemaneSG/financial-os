# PP-1A Transaction-Spine — Local Verification Evidence

**Date:** August 18, 2026
**Scope:** Credential-free local database foundation only
**Result:** Pass

## Proven outcome

Financial OS now has a locally verified source-fact boundary for a future Plaid
Sandbox worker. It stores Plaid Item and account internals privately, keeps only
a Supabase Vault UUID for a future access token, exposes transaction facts only
through the existing exact-owner policy, and applies a complete incremental sync
batch plus its final cursor atomically.

The verification used only synthetic identifiers, amounts, merchants, claims,
and a synthetic Vault value. It did not call Plaid, Actual Budget, the receipt
service, or a hosted Supabase project.

## Acceptance matrix

| Gate | Result |
|---|---|
| Blank local database rebuild from all migrations | Pass |
| Existing owner-authorization regression | Pass — 26 assertions |
| Existing Hosted Link regression | Pass — 34 assertions |
| PP-1A transaction-spine security and behavior | Pass — 54 assertions |
| Database lint across `extensions`, `private`, and `public` | Pass — no findings |
| Exact-owner, stale-token, non-owner, inactive-owner, and native-token isolation | Pass |
| Client denial for private Item/account data, Vault, and sync functions | Pass |
| Added/modified/removed complete-batch application with final cursor | Pass |
| Stale cursor and cross-owner rejection before changes | Pass |
| Invalid account, currency, and amount complete rollback | Pass |
| Replay idempotency and pending-to-posted audit behavior | Pass |
| Fixed-point active posted-spend total | Pass |
| Targeted changed-file secret scan | Pass — no findings |
| Repository private-data scan | Pass |
| Generated companion-bundle credential scan | Pass |
| Whitespace validation | Pass |

Total database assertions: **114 passed**.

## Test-runner note

Docker Desktop does not currently share the repository's `supabase/tests`
directory, so the Supabase CLI test wrapper could not mount that folder. The
same tracked SQL test files were copied into the already-running isolated local
database container and executed with fail-fast PostgreSQL settings. This changes
only test transport, not the migrations, pgTAP assertions, transaction behavior,
or database under test.

## Security boundary retained

- No plaintext Plaid access-token column exists.
- The future access token is represented only by a foreign-keyed Vault secret
  UUID in a private table.
- Client roles cannot read private Item/account rows, Vault plaintext, or invoke
  service synchronization functions.
- Transaction facts use forced RLS and the unchanged Firebase owner predicate.
- Amounts are signed integer minor units with an ISO currency code.
- Removed source transactions remain auditable and are excluded from active
  spend by `removed_at`.

## Explicitly not proven

- Plaid public-token exchange, pagination, mutation-during-pagination restart,
  webhook verification, or production institutions
- Hosted migration or deployment
- Actual Budget connection, account mapping, or transaction import
- Receipt matching or reflection
- Real financial data or personal-production acceptance

Those belong to PP-1B and later execution packets.
