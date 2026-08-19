# Financial OS Companion — Current Status

**Snapshot:** August 18, 2026
**Owner:** Yemane
**Operating lead:** Codex
**Phase:** Desktop-first direction accepted; PP-1A transaction spine locally verified; PM-0B paused
**Working branch:** `codex/premium-mobile-bootstrap`
**Implementation checkpoint:** `1846b61` (premium receipt adapter)
**Operating receipt collector:** Unchanged and continuing independently

## Current outcome

The owner accepted a desktop-first personal-production direction on August 18:
Actual Budget will be the laptop ledger, budget engine, and desktop UI; the
existing phone receipt collector remains unchanged; Supabase will hold Plaid
source facts; and a narrow local bridge will later project posted transactions
into Actual. PP-1A now provides the credential-free, owner-isolated transaction
spine required before a Plaid Sandbox sync worker can be added.

## Completed

- Controlled research Tracks 1–8 and consolidation
- Shared-conversation idea recovery and focused competitor/HCI correction
- Premium-mobile PRD
- Opus architecture proposal normalized against current vendor documentation
- Codex architecture gate review
- Separate product-track and GitHub delivery decisions recorded
- Premium-mobile roadmap, canonical architecture candidate, threat model,
  security addendum, and revised Slice 0 packet prepared
- Dedicated premium-mobile branch created from `origin/main`
- [Private GitHub Project](https://github.com/users/YemaneSG/projects/2) created
  and linked; PM-0 issues #13–#18 seeded
- Initial Gate A reviews completed: two Approve with conditions and one Reject;
  the rejected packet conditions were corrected in revision 2
- Gate A revision-2 re-review completed: one Approve and two Approve with
  conditions; no blocking/high design finding remains
- Owner approved the architecture, security addendum, threat model, PM-0A packet,
  synthetic/free/no-upgrade Sandbox actions, and official dependency downloads
- Owner-approved Gate A snapshot committed at `afef862`, pushed, and opened as
  draft pull request #19
- Isolated Angular/Capacitor scaffold, native project preparation, frozen
  dependency graph, and credential-free mobile CI job completed locally
- Mobile scaffold committed at `5b2d8c1`; credential-free GitHub CI run #48 passed
- Local Supabase owner predicate, restrictive RLS proof, and caller-scoped Edge
  Function boundary implemented; 26 database assertions and 6 boundary tests pass
- Isolated free hosted Supabase project created in the approved Ohio region;
  Firebase third-party trust, migration, owner relationship, and Edge Function deployed
- Hosted database matrix passes all 26 assertions; anonymous function access is
  fail-closed and unsupported methods are rejected
- Firebase-signed hosted lifecycle passes: valid owner 204, stale version 403,
  refreshed version 204, inactive owner 403, disabled provider 403, restored 204
- Direct Data API/RLS returns exactly the one synthetic proof row; the temporary
  synthetic identity was deleted and its temporary sign-in provider disabled
- Plaid Hosted Link local boundary passes 23 function tests and 34 database
  assertions; database lint and Edge runtime type checks pass
- Hosted private session migration and 10-assertion smoke pass; create/status
  Edge Functions are deployed with anonymous POST denied and GET rejected
- Plaid Sandbox credentials are stored only as encrypted Edge Function secrets;
  after a private terminal diagnostic briefly rendered the initial Sandbox
  secret, it was rotated, the replacement was verified and deployed, the old
  secret was revoked, and terminal/browser credential state was cleared
- Live owner authorization and Hosted Link creation pass with 204 and 201
- Live Sandbox completion returns `succeeded` twice, explicit exit returns
  `cancelled` twice, and controlled expiry returns `expired` twice; none of the
  status responses contains a public token, link token, or access token
- Synthetic cleanup completed: three session rows and one owner row removed,
  two temporary Firebase users deleted, temporary Email/Password disabled,
  temporary Identity Toolkit API enablement reversed, and the temporary
  Firebase Authentication Admin role removed and verified absent
- Owner explicitly authorized the bounded PM-0B publication, credential-free
  current-platform builds, one owner-controlled HTTPS Universal/App Link, and
  synthetic real-iPhone/Android-emulator return tests on August 16, 2026
- Corrected the PM-0A server/native completion-scheme mismatch before device use
- Added an exact callback classifier and coordinator that discards raw URL
  material, treats the callback only as a wake-up, and never displays success
  without the server-held session result
- Added fixed custom-scheme declarations for iOS and Android and a shared iOS
  build scheme; an HTTPS Universal/App Link remains intentionally absent until
  the real host and platform associations exist
- Added path-scoped GitHub native CI for Android and macOS 26/Xcode 26 plus a
  generated-bundle credential scan
- Local PM-0B preparation passes mobile lint, type checking, 17 tests, production
  build, 25 Edge-function tests, plist/XML checks, private-data scan, bundle scan,
  and whitespace validation
- Corrected the Android runner to Java 21 and obtained green Android and macOS
  26/Xcode 26 builds in native run 31970837438; full CI run 31970837452 also
  passed its final gate
- Owner stopped the PM-0B debugging loop and authorized bounded synthetic PM-1A
  product work under a 45-minute timebox
- Replaced the visible native-proof page with a premium mobile Home, searchable
  Activity, and accessible three-card Reflect experience
- Added touch swipe, labeled non-swipe choices, skip-as-missing-evidence,
  completion, and immediate undo behavior
- Verified all three screens at a 390 × 844 viewport; mobile lint, type checking,
  19 tests, production build, credential scan, and private-data scan pass
- Owner reprioritized premium receipt capture and a visible receipt-data/status
  surface under a 30-minute bounded implementation packet
- Added a premium Capture screen, ordered multi-photo/HEIC draft handling, the
  frozen create/direct-upload/finalize adapter, and recent receipt status states
- Verified the empty and synthetic-photo draft experiences at 390 × 844;
  mobile lint, type checking, 23 tests, production build, bundle scan, and
  private-data scan pass
- Checkpointed the complete premium receipt adapter at `1846b61` before changing
  the product direction or transaction data model
- Recorded DT-DEC-007: Actual Budget is the desktop ledger/UI, the existing app
  is the companion, Supabase is the Plaid source-fact boundary, and Financial OS
  owns matching and feedback
- Added PP-1A's private Plaid Item/account state, Vault-only access-token
  references, owner-scoped transaction facts, and an atomic complete-batch sync
  function with stale-cursor protection
- Rebuilt the local Supabase database from a blank state and passed 114 database
  assertions: 26 owner-authorization, 34 Hosted Link, and 54 transaction-spine
  checks; database lint, targeted secret scan, repository private-data scan,
  generated-bundle credential scan, and whitespace validation also pass

## In progress / next implementation boundary

- PP-1B: a server-only Plaid Sandbox exchange and `/transactions/sync` worker
  that submits only complete pages to the verified database function
- PP-2: a local Node bridge using the official `@actual-app/api`, with explicit
  account mapping and posted-only idempotent imports
- PP-3: deterministic receipt-to-posted-transaction matching and review
- Private runtime injection and authenticated real receipt API acceptance for
  the already-checkpointed premium capture adapter
- PM-0B native callback correction remains intentionally paused; web-first use
  is not blocked by it

## Blockers and permissions

| Item | Needed for | Status |
|---|---|---|
| GitHub Project authorization | Maintain private board and issues | Complete |
| Architecture/security/packet approval | Begin Slice 0 implementation | Complete |
| Isolated development Supabase project authority | Hosted auth/RLS proof | Complete; isolated free project and hosted matrix verified |
| Private Firebase configuration and minimum custom-claim authority | Third-party auth proof | Complete; synthetic users deleted, temporary provider/API disabled, temporary admin role removed |
| Plaid developer Sandbox credentials | Hosted Link proof | Complete; stored as encrypted backend secrets only |
| Official dependency registry access | Angular/Capacitor/Supabase scaffold | Authorized |
| Modern Xcode 26 host/runner and real iPhone | PM-0B native build/return evidence | GitHub macOS 26/Xcode 26 compile passed; signed real-iPhone delivery still required |
| Android SDK/emulator or hosted runner | PM-0B Android build/return evidence | GitHub Android compile and emulator boot passed; latest callback was rejected by local policy |
| Owner-controlled HTTPS Universal/App Link | Institution OAuth return and native mode | Exact host and platform association still required; no placeholder committed |
| Claude Google reauthentication | Preferred implementation lead/independent Claude review | Blocked by provider reauthentication; alternative Codex agents remain available |

No Plaid Trial/live access, real bank connection, production deployment, cloud
schema push, Actual mutation, or receipt-system change occurred in PP-1A.

## Next three actions

1. Implement PP-1B against Plaid Sandbox only: token exchange, paginated sync,
   cursor-mutation restart, and privacy-safe structured errors.
2. Confirm Actual server access and add the local posted-only import bridge with
   one explicitly mapped synthetic account before any real financial data.
3. Connect the frozen receipt adapter privately, then add deterministic matching
   and a small review surface; keep native callback work off the critical path.

## Active canonical artifacts

- `docs/product/premium-mobile-app-PRD.md`
- `docs/product/open-items-and-decisions.md` — DT-DEC-005/006/007
- `docs/security/premium-mobile-control-addendum.md`
- `docs/security/premium-mobile-threat-model.md`
- `docs/architecture/premium-mobile-system-architecture.md`
- `research/architecture_runs/2026-08-15-premium-mobile-v1/OPUS-ARCHITECTURE-PROPOSAL.md`
- `research/architecture_runs/2026-08-15-premium-mobile-v1/CODEX-ARCHITECTURE-GATE-REVIEW.md`
- `docs/implementation/execution-packets/premium-mobile-slice-0-auth-plaid-spike.md`
- `docs/implementation/execution-packets/personal-production-slice-1a-transaction-spine-schema.md`
- `docs/implementation/evidence/personal-production-pp1a-transaction-spine-2026-08-18.md`

## Last known-good definition

For the receipt product, `origin/main` remains the production baseline and was
not changed. For the companion track, `1846b61` is the receipt-adapter checkpoint.
PP-1A is the current locally verified data-foundation state; it is not a hosted
or live-bank release and will receive its commit reference after this evidence
set is checkpointed.
