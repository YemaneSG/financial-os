# How to restart FinancialOs on GCP

> **Status (2026-12-05): This document is OUTDATED.** All cloud resources
> listed below have been deleted and the project's billing is unlinked.
> See `docs/operations/runbooks/gcp-full-shutdown-2026-12-05.md` for the
> shutdown record and the current restart-from-scratch procedure.

Project: `financial-os-b460c93d`

## Historical pause/resume commands (resources no longer exist)

The commands below applied to the original `financial-os-dev` Cloud SQL
instance and the `financial-os-dev-api` / `-worker` Cloud Run services.
Those have all been deleted. Keeping the commands here for reference only.

### Start everything back up (historical)

```bash
# 1. Start Cloud SQL first (takes ~2 min to become ready)
gcloud sql instances patch financial-os-dev \
  --activation-policy=ALWAYS \
  --project financial-os-b460c93d

# 2. Start Cloud Run services
gcloud run services update financial-os-dev-api \
  --min-instances=1 \
  --project financial-os-b460c93d --region us-central1

gcloud run services update financial-os-dev-worker \
  --min-instances=1 \
  --project financial-os-b460c93d --region us-central1
```

### Pause everything — DID NOT ACTUALLY STOP BILLING

```bash
# Stop Cloud Run (scale to zero)
gcloud run services update financial-os-dev-api \
  --min-instances=0 \
  --project financial-os-b460c93d --region us-central1

gcloud run services update financial-os-dev-worker \
  --min-instances=0 \
  --project financial-os-b460c93d --region us-central1

# Stop Cloud SQL — WARNING: NOT FREE
gcloud sql instances patch financial-os-dev \
  --activation-policy=NEVER \
  --project financial-os-b460c93d
```

### Why the "pause" didn't stop charges

Cloud SQL `activation-policy=NEVER` halts vCPU/RAM only. The SSD data disk,
automated backups, PITR transaction logs, and reserved internal IP continue
to bill every day. Approx. $5–10/month on this instance while "paused".

The only way to actually stop Cloud SQL charges is to delete the instance
(or unlink billing from the project).

## Current state (2026-12-05)

- Cloud SQL `financial-os-dev`: **deleted**
- Cloud Run `financial-os-dev-api`, `-worker`: **deleted**
- Cloud Scheduler `financial-os-dev-reconcile`: **deleted**
- Artifact Registry repo `financial-os`: **deleted**
- Storage buckets `*-evidence-dev`, `*-tfstate`, `*_cloudbuild`: **deleted**
- Reserved IP `financial-os-dev-sql-ip`: **deleted**
- Project billing: **unlinked**

Backups of everything saved locally at
`backups/gcp-shutdown-20261205/`.

## To bring FinancialOS back online

See `docs/operations/runbooks/gcp-full-shutdown-2026-12-05.md` §7.

Short version: re-link billing, restore the tfstate bucket, `terraform apply`
to recreate infra, rebuild and push the container image, redeploy Cloud Run,
optionally restore the DB from `backups/gcp-shutdown-20261205/sql/*.sql.gz`.

Before doing any of this, set a budget alert on billing account
`012723-2D9936-7044B1` and enable BigQuery billing export so the next bill
is observable from day one.

## Notes

- Make sure gcloud is authenticated with the personal account:
  `gcloud config set account yemane.sg@gmail.com`
- The biostack project (`~/Code/biostack`) does not touch this GCP project
  and is unaffected by any of the above.
