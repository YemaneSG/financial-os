# GCP Full Shutdown — 2026-12-05

**Project**: `financial-os-b460c93d` (FinancialOs personal)
**Billing account**: `012723-2D9936-7044B1` (FinancialOS)
**Account**: `yemane.sg@gmail.com`
**Executed by**: Yem, via Claude Code (Opus 4.7), biostack session
**Outcome**: Zero recurring GCP cost. All personal projects now have `billingEnabled: false`.

## 1. Why this happened

Yem noticed ongoing GCP charges on the FinancialOS billing account and asked
what was being billed. Investigation showed the project had been "paused" on
2026-08-30 per `how-to-restart-gcp.md` (Cloud Run scaled to zero, Cloud SQL set
to `activation-policy=NEVER`), but charges were continuing.

### Root cause of the surprise bill

**STOPPED Cloud SQL is not free.** Setting `activation-policy=NEVER` only halts
the vCPU/RAM. The following continue to bill:

- Allocated SSD data disk (10 GB `PD_SSD` on the `db-g1-small` tier)
- Automated backups (7 nightly backups retained)
- Point-in-time recovery transaction logs (PITR was enabled)
- The reserved internal IP for the instance

Rough running cost while "paused": **~$5–10/month**. While running:
~$25–35/month.

Secondary contributors (smaller but non-zero):

- Artifact Registry repo `financial-os`: 2.4 GB of container images, ~$0.24/mo
- Cloud Scheduler job firing every 5 min, triggering Cloud Run cold starts
- Cloud Storage buckets (~90 MB): pennies/mo

## 2. Pre-shutdown inventory

Captured before any destructive action. This is the ground truth the shutdown
plan was built from.

### Projects owned by `yemane.sg@gmail.com`

| Project ID | Billing before | Note |
|---|---:|---|
| `boxwood-weaver-423416-m1` | disabled | "My First Project" scratch |
| `financial-os-b460c93d` | **enabled** | **only active biller** |
| `project-1-website-on-cloud` | disabled | tutorial |
| `project-2-fraud-detection` | disabled | tutorial |

### Resources in `financial-os-b460c93d`

| Service | Resource | Config |
|---|---|---|
| Cloud SQL | `financial-os-dev` | `db-g1-small`, PG 15, 10 GB PD_SSD, PITR on, backups on, STOPPED since ~2026-08-30 |
| Cloud Run | `financial-os-dev-api` | us-central1, `cpu=1 mem=512Mi`, `cpu-throttling=true`, maxScale=5 |
| Cloud Run | `financial-os-dev-worker` | us-central1, `cpu=2 mem=2Gi`, **`cpu-throttling=false`**, maxScale=3 |
| Cloud Scheduler | `financial-os-dev-reconcile` | `*/5 * * * *` UTC → HTTP → api |
| Artifact Registry | `financial-os` | DOCKER, us-central1, 2.4 GB |
| Storage | `financial-os-b460c93d-financial-os-evidence-dev` | 58 MB |
| Storage | `financial-os-b460c93d-financial-os-tfstate` | 264 KB |
| Storage | `financial-os-b460c93d_cloudbuild` | 32 MB |
| Compute | `financial-os-dev-sql-ip` | internal, VPC_PEERING, global |
| Compute | `serverless-ipv4-…` | internal, serverless-managed, us-central1 |
| Networks | `default` VPC + servicenetworking peering | free |

No Compute Engine VMs, no persistent disks, no BigQuery datasets, no Vertex AI
endpoints/models, no external static IPs. Project was dormant (no audit
activity in the prior 30 days).

### Confirmed independence from biostack

- `grep -r financial-os ~/Code/biostack` → no matches
- `grep -r biostack ~/Code/FinancialOs` → only incidental mentions in evidence
  docs; no runtime dependency
- biostack runs on Supabase + Vercel; it does not touch this GCP project

### What could not be retrieved from CLI

- **Actual dollar amounts for any prior month.** BigQuery billing export was
  never enabled on account `012723-2D9936-7044B1`, and enabling it now would
  not backfill. For historical $ amounts the only source is the console
  billing report.

## 3. Decisions

Captured via `AskUserQuestion` prompts with Yem before execution.

### D1 — Cloud SQL export before delete

**Options considered**:
1. Export to a local `.sql.gz`, then delete *(chosen)*
2. Delete without export
3. Leave Cloud SQL alone

**Decision**: Option 1. Start instance briefly, export both databases to the
evidence bucket, download locally, then delete the instance (which also
deletes all backups and PITR logs).

**Reasoning**: The export is cheap (~$0.10 of transient cost, ~5 minutes) and
preserves optionality. Even if the dev DB is believed empty, verifying from a
local dump is cheaper than regret.

### D2 — Storage bucket disposition

**Options considered**:
1. Download all 3 locally, then delete all 3 *(chosen, recommended)*
2. Keep tfstate bucket in-cloud, delete the other two
3. Delete all three immediately with no backup

**Decision**: Option 1. All buckets downloaded to local, then deleted. Keeping
tfstate in-cloud would leave ~$0.01/mo and would also require keeping billing
linked to be usable — against the stop-all-charges goal.

### D3 — Post-delete billing linkage

**Options considered**:
1. Unlink billing from the project *(chosen, recommended)*
2. Leave billing linked (trust the deletes)
3. Delete the entire project (30-day grace, then permanent)

**Decision**: Option 1. Unlinking billing is a belt-and-suspenders defense:
even if a resource was missed somewhere, nothing can bill. The project itself
and all local code remain usable. Reversible — re-link billing to restore
service.

## 4. Actions taken

Executed 2026-12-05 in this order:

### 4.1 Back up buckets locally

```bash
BK=/Users/Yemane/Code/FinancialOs/backups/gcp-shutdown-20261205
mkdir -p "$BK"/buckets/{evidence-dev,tfstate,cloudbuild} "$BK/sql"
gcloud storage cp -r "gs://financial-os-b460c93d-financial-os-evidence-dev/*" "$BK/buckets/evidence-dev/" --project=financial-os-b460c93d
gcloud storage cp -r "gs://financial-os-b460c93d-financial-os-tfstate/*"       "$BK/buckets/tfstate/"       --project=financial-os-b460c93d
gcloud storage cp -r "gs://financial-os-b460c93d_cloudbuild/*"                  "$BK/buckets/cloudbuild/"    --project=financial-os-b460c93d
```

### 4.2 Export Cloud SQL

```bash
# Start instance (takes ~2 min to reach RUNNABLE)
gcloud sql instances patch financial-os-dev --activation-policy=ALWAYS --project=financial-os-b460c93d

# Grant SQL service account write on export bucket
SA=p839994847482-wo0bff@gcp-sa-cloud-sql.iam.gserviceaccount.com
gcloud storage buckets add-iam-policy-binding "gs://financial-os-b460c93d-financial-os-evidence-dev" \
  --member="serviceAccount:$SA" --role="roles/storage.objectAdmin" --project=financial-os-b460c93d

# Export (offloaded so instance stays responsive)
gcloud sql export sql financial-os-dev \
  "gs://financial-os-b460c93d-financial-os-evidence-dev/exports/20261205T195617-financialos.sql.gz" \
  --database=financialos --project=financial-os-b460c93d --offload

# Download the export locally
gcloud storage cp "gs://financial-os-b460c93d-financial-os-evidence-dev/exports/*.sql.gz" \
  "$BK/sql/" --project=financial-os-b460c93d
```

Export verified: 38 KB compressed / ~200 KB uncompressed SQL. Small dev DB.

Only the `financialos` application database was exported. The `postgres`
system database was not — it contains no application data.

### 4.3 Delete resources

```bash
# Scheduler first (stops future invocations into deleted services)
gcloud scheduler jobs delete financial-os-dev-reconcile --location=us-central1 --project=financial-os-b460c93d --quiet

# Cloud Run
gcloud run services delete financial-os-dev-api    --region=us-central1 --project=financial-os-b460c93d --quiet
gcloud run services delete financial-os-dev-worker --region=us-central1 --project=financial-os-b460c93d --quiet

# Cloud SQL (also wipes backups + PITR logs — irreversible)
gcloud sql instances delete financial-os-dev --project=financial-os-b460c93d --quiet

# Artifact Registry (2.4 GB of images)
gcloud artifacts repositories delete financial-os --location=us-central1 --project=financial-os-b460c93d --quiet

# Storage buckets
for b in financial-os-b460c93d-financial-os-evidence-dev financial-os-b460c93d-financial-os-tfstate financial-os-b460c93d_cloudbuild; do
  gcloud storage rm --recursive "gs://$b" --project=financial-os-b460c93d --quiet
done

# Reserved IPs
gcloud compute addresses delete financial-os-dev-sql-ip --global --project=financial-os-b460c93d --quiet
```

### 4.4 Unlink billing

```bash
gcloud billing projects unlink financial-os-b460c93d
```

## 5. Post-shutdown state (verified)

| Resource | State |
|---|---|
| Cloud SQL instances | 0 |
| Cloud Run services | 0 |
| Cloud Scheduler jobs | 0 |
| Artifact Registry repos | 0 |
| Storage buckets | 0 |
| Global static IPs | 0 |
| `financial-os-b460c93d` billing | **disabled** |
| All other personal projects billing | already disabled |

### Residual items (free, intentionally left)

- `serverless-ipv4-…` internal address, held by a serverless address
  reservation. Internal IPs do not bill. Auto-releases over time.
- VPC peering `servicenetworking-googleapis-com` on the `default` network.
  Free.
- Default VPC firewall rules (`default-allow-ssh`, `-icmp`, `-internal`,
  `-rdp`). Free.
- Enabled APIs on the project. Enabling an API has no cost; only usage bills.
  With no resources and no linked billing, nothing can be used.

### Billing tail

Cloud SQL PITR and backup line items may continue appearing on the invoice for
1–2 days after shutdown as pro-rated final usage. These are expected and will
drop to zero.

## 6. Local backups

**Location**: `/Users/Yemane/Code/FinancialOs/backups/gcp-shutdown-20261205/`

```text
backups/gcp-shutdown-20261205/
├── sql/
│   └── 20261205T195617-financialos.sql.gz   (38 KB — full financialos DB)
└── buckets/
    ├── evidence-dev/   (58 MB)
    ├── tfstate/        (264 KB — Terraform state for dev environment)
    └── cloudbuild/     (32 MB — Cloud Build source archives)
```

This directory is **not** tracked in git (parent `backups/` should be in
`.gitignore`; verify if adding). It is the only remaining copy of this data.

## 7. How to restart from scratch

The previous `how-to-restart-gcp.md` playbook is obsolete — the resources it
restarted no longer exist. To bring FinancialOS back online:

1. Re-link billing to the project:
   ```bash
   gcloud billing projects link financial-os-b460c93d --billing-account=012723-2D9936-7044B1
   ```
2. Restore the Terraform state bucket from local backup:
   ```bash
   gcloud storage buckets create gs://financial-os-b460c93d-financial-os-tfstate --project=financial-os-b460c93d --location=us-central1
   gcloud storage cp -r backups/gcp-shutdown-20261205/buckets/tfstate/* gs://financial-os-b460c93d-financial-os-tfstate/
   ```
3. Re-provision with Terraform from `infra/environments/dev/` (the state will
   point at deleted resources — expect to `terraform apply` a full recreate,
   or `terraform state rm` the dangling resources first).
4. Rebuild and push the container image via `cloudbuild/`.
5. Deploy Cloud Run services. If the DB matters, restore from
   `backups/gcp-shutdown-20261205/sql/*.sql.gz` with
   `gcloud sql import sql` or `psql` against a new instance.

**Before doing any of this**, decide whether the project needs to run at all.
Design in a cost ceiling (budget alert on the billing account) and a way to
actually get to zero when idle (either delete instance or use a smaller
footprint than `db-g1-small` with PITR).

## 8. Lessons

1. **"STOPPED" is not "off" for Cloud SQL.** The only way to stop Cloud SQL
   charges is to delete the instance. Document this in any runbook that uses
   the word "pause".
2. **Billing export should be enabled on day one of any new project.** Without
   it, no CLI, dashboard, or agent can reconstruct historical cost — you are
   stuck with whatever the console happens to show. Set it up in the project
   bootstrap.
3. **Budget alerts.** A dormant project should have a monthly budget alert at,
   say, $5 — so the first month of unexpected charges triggers an email, not
   four months.
4. **Unlinking billing is the safest "stop everything now" lever.** It's
   reversible and defends against resources the human forgot about.
