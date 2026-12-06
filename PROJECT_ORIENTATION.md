# Project Orientation — Financial OS / DollarTrace

> Open this file when you've been away from the project and need to re-enter
> quickly. Last refreshed 2026-12-05.

## 1. What this project is

A **private, single-owner financial data application**. One monorepo, two
product tracks that share a small amount of foundation (repo tooling, root
configs, dependencies) but are otherwise independent:

1. **Receipt track** — operational core. Installable iPhone PWA for receipt
   capture → FastAPI service on Cloud Run → raw image in GCS → Postgres
   (Cloud SQL) with Vertex AI Gemini doing async structured extraction. This
   is the track that passed **Gate A on 2026-08-12** (with conditions).
2. **Premium mobile track** — Angular 22 + Capacitor app under `apps/mobile/`
   backed by Supabase + Plaid Sandbox. Isolated from the receipt track;
   consumes receipt data only via a stable read API.

**Last accepted product direction (2026-08-18, decision `DT-DEC-007`)**:
desktop-first, with Actual Budget as the ledger. Last work shipped was
`PP-1A — Transaction-spine schema` (commit `bf2d3b6`). Repo has been dormant
since 2026-08-30.

### A note on names

- **"Financial OS"** — working name. Used in the repo directory, README,
  AGENTS.md, CLAUDE.md, and most code.
- **"DollarTrace"** — approved product name (per `PRD.md`). The rename
  implementation was explicitly **deferred**, so both names appear in the
  repo. This is intentional, not drift. See
  `docs/product/open-items-and-decisions.md` for the decision record.

## 2. Monorepo shape

```
FinancialOs/
├── apps/
│   ├── api/         # FastAPI entrypoint (thin wrapper around src/financial_os)
│   ├── web/         # React 18 + Vite PWA  (@financial-os/web)
│   └── mobile/      # Angular 22 + Capacitor  (financial-os-mobile)
├── src/financial_os/  # Python package — domain / services / adapters / routers
├── contracts/       # FROZEN: openapi.yaml + extraction-result.schema.json
├── alembic/         # Postgres migrations (receipt track)
├── supabase/        # SQL migrations + Edge Functions (premium track)
├── infra/           # Terraform — modules/* + environments/dev/
├── docs/            # Canonical documentation (see §4)
├── scripts/         # Bootstrap SQL, private-data scanners, GCP env helpers
├── research/        # Pre-work; tier-6 per AGENTS.md (keep, don't move)
├── tests/{unit,integration,contract,security,e2e,fixtures}/
├── .github/workflows/  # ci.yml, deploy.yml, backfill-dedup-once, premium-mobile-native
└── backups/         # LOCAL ONLY (gitignored) — GCP shutdown exports 2026-12-05
```

Root files to know: `AGENTS.md` (canonical policy), `CLAUDE.md` (adapter for
Claude Code), `README.md`, `package.json` (pnpm workspace), `pyproject.toml`,
`alembic.ini`, `firebase.json`, `how-to-restart-gcp.md` (marked outdated).

## 3. How to run it locally

**Prerequisites**: Python 3.12+, Node 20+, pnpm 11+, Docker (local Postgres),
Supabase CLI (premium track only).

```bash
# Python backend (receipt API/worker)
python -m venv .venv && source .venv/bin/activate
pip install -e ".[dev]"
cp .env.example .env            # fill GCP_PROJECT_ID, FIREBASE_PROJECT_ID, DATABASE_URL
alembic upgrade head
uvicorn apps.api.main:app --reload

# Web PWA (receipt track)
corepack enable && pnpm install --frozen-lockfile
pnpm dev                        # → apps/web

# Mobile (premium track)
pnpm mobile:dev                 # → apps/mobile (ng serve)

# Supabase (premium track)
pnpm premium:db:start
pnpm premium:db:test
```

**Important**: Any end-to-end path that touches **Cloud Storage, Cloud SQL,
Cloud Tasks, or Vertex AI will fail** — those resources were deleted
2026-12-05 and billing is unlinked from `financial-os-b460c93d`. Local dev
with Dockerized Postgres + mocked GCP adapters still works. To go live again,
see §6 of `docs/operations/runbooks/gcp-full-shutdown-2026-12-05.md`.

## 4. Where to find what

| You want… | Path |
|---|---|
| Product requirements (receipt) | `docs/product/PRD.md` |
| Product requirements (premium mobile) | `docs/product/premium-mobile-app-PRD.md` |
| Roadmap + sprint sequence | `docs/product/roadmap.md` |
| Open items + accepted decisions | `docs/product/open-items-and-decisions.md` |
| System architecture | `docs/architecture/system-architecture.md` |
| Data model | `docs/architecture/data-architecture.md` |
| Frozen API contract | `contracts/openapi.yaml` |
| Frozen extraction schema | `contracts/extraction-result.schema.json` |
| Current execution packet | `docs/implementation/execution-packets/` |
| Shipped evidence per slice | `docs/implementation/evidence/` |
| Gate A review verdict | `docs/reviews/gate-a/synthesis-and-disposition.md` |
| Security baseline | `docs/security/control-baseline.md` |
| Runbooks | `docs/operations/runbooks/` |
| Governance + agent roles | `AGENTS.md`, `docs/governance/ai-development-operating-model.md` |
| Terraform (deployment infra) | `infra/environments/dev/` + `infra/modules/*` |
| DB migrations | `alembic/versions/` (receipt), `supabase/migrations/` (premium) |

## 5. Shortest path back in (resume in ~30 min)

1. Read **four** things, in order:
   - `docs/product/open-items-and-decisions.md`
   - `docs/product/roadmap.md`
   - Latest packet in `docs/implementation/execution-packets/`
   - `docs/reviews/gate-a/synthesis-and-disposition.md`
2. Decide direction: continue PP-1A → PP-1B (Plaid Sandbox ingestion), or
   pivot. Last accepted direction is desktop-first + Actual Budget bridge.
3. Bring up local env: `cp .env.example .env`, local Postgres,
   `alembic upgrade head`, `supabase start`.
4. (Optional) Branch hygiene: 22 local branches exist, most from sprint 2c
   `agent/*` fan-out. `git branch --merged main` will show safe-to-prune
   candidates. Don't delete `.claude/worktrees/{s2c-discovery,s2c-integrity}/`
   casually — use `git worktree remove` so metadata stays consistent.
5. If going live on GCP again: see
   `docs/operations/runbooks/gcp-full-shutdown-2026-12-05.md` §7.

## 6. Current state snapshot (2026-12-05)

- **GCP**: all resources deleted, billing unlinked. Nothing can bill until
  explicitly re-linked.
- **Local backups**: `backups/gcp-shutdown-20261205/` holds a full DB dump
  and all three bucket contents (~90 MB). Gitignored.
- **Git**: current branch `codex/premium-mobile-bootstrap`; working tree
  clean after the 2026-12-05 documentation push.
- **No CI/CD running** against the dev project (nothing to deploy to).

## 7. Things worth double-checking before heavy changes

- **Frozen contracts**: `contracts/openapi.yaml`,
  `contracts/extraction-result.schema.json`, and shipped `alembic/versions/*`
  files are under the supervisor delta protocol (AGENTS.md §6). Don't edit
  without a controlled delta.
- **Two product tracks share one `package.json` and `pyproject.toml`** —
  dependency bumps affect both; test both.
- **Nested worktrees** inside `.claude/worktrees/` have their own `.git`
  metadata; use `git worktree remove`, not `rm -rf`.
- **No secrets tracked** as of this snapshot (`.gitignore` covers `.env`,
  service-account JSON, receipts, statements, and `/backups/`). Keep that
  discipline.
