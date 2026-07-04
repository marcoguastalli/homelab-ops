# homelab-ops

Executable operations for the
[kirito.com homelab platform](https://github.com/marcoguastalli/homelab-docs):
the deploy pipeline scripts, health/backup/maintenance automation, and
the reusable CI workflows every other repo calls. This repo owns *how
things are operated* — never *what runs* (that's
[homelab-infrastructure](https://github.com/marcoguastalli/homelab-infrastructure)
and [homelab-services](https://github.com/marcoguastalli/homelab-services)).

## Script contracts

These CLIs are the couplings other repos rely on
([architecture/002](https://github.com/marcoguastalli/homelab-docs/blob/main/architecture/002-repository-model.md)),
so changing them is a breaking change (major bump + migration notes).

| Script | Contract |
|---|---|
| `scripts/deploy/deploy.sh <repo> <stack> [ref]` | The only path to production: checkout exact ref → validate with real secrets → pull → up → health gate → record SHA. Compose stacks (`compose.yaml`) or script stacks (`apply.sh`). |
| `scripts/deploy/rollback.sh <repo> <stack> [ref]` | Redeploy at last-known-good SHA (from `state/<stack>.deployed`) or explicit ref |
| `scripts/checks/health-check.sh <stack> [timeout]` | All containers running+healthy, then HTTPS through Traefik (<500 = pass) |
| `scripts/checks/smoke-test.sh` | Platform-wide: networks, every deployed stack up, ingress, split-horizon DNS |
| `scripts/backup/pre-backup-export.sh` | Nightly pre-Duplicati: per-stack `dump.sh` hooks, manifests, backup canary |
| `scripts/backup/verify-backup.sh` | Weekly: freshness (<26 h) + canary restore + checksum compare |
| `scripts/restore/restore-stack.sh <repo> <stack>` | Executable RB-003: stop → preserve → restore data → redeploy |
| `scripts/maintenance/update-check.sh [dirs…]` | Markdown report of pinned images vs registry (skopeo) |
| `scripts/maintenance/prune.sh` | Dangling images + build cache only (rollbacks need old tagged images) |
| `scripts/maintenance/disk-health.sh` | df thresholds + SMART; non-zero on findings |
| `scripts/maintenance/install-schedules.sh` | Installs the homelab user's crontab (idempotent, marker-managed) |

All scripts source `scripts/lib/common.sh` (paths, logging, error traps,
the flock deploy lock in `/srv/homelab/state/deploy.lock`) and follow
[STD-005](https://github.com/marcoguastalli/homelab-docs/blob/main/standards/STD-005-shell-coding-standards.md).

## Workflows

| Workflow | Trigger | Runner | Purpose |
|---|---|---|---|
| `reusable-validate.yml` | `workflow_call` | hosted | yamllint, markdownlint, gitleaks + optional compose/shell jobs — called by every repo's ci |
| `reusable-deploy.yml` | `workflow_call` | hosted → **self-hosted** | changed-stack detection → serialized deploy → rollback on failure |
| `ci.yml` | PR / push main | hosted | this repo's own five checks |
| `sync.yml` | push main | self-hosted | refresh the Pi's clone of this repo |
| `nightly-validation.yml` | cron 02:00 | hosted | every repo's main still green + Trivy scan of all pinned images |
| `backup-verification.yml` | cron Sun 04:00 | self-hosted | canary restore; failure opens a `backup-alert` issue |
| `update-report.yml` | cron Mon 06:00 | hosted | maintains the "Available image updates" issue |

## Scheduling split

Two schedulers, on purpose:

- **On-Pi cron** (`install-schedules.sh`) for what must work with GitHub
  unreachable: nightly pre-backup export (02:30), weekly disk health and
  prune.
- **GitHub Actions cron** for what needs GitHub anyway: nightly
  validation, backup verification (needs the alert issue), update report.

## Emergency use (GitHub down)

Everything deploy-critical works from the Pi's local clones:

```bash
sudo -iu homelab
/srv/homelab/repos/homelab-ops/scripts/deploy/deploy.sh homelab-services <stack>
```

## `duplicati/`

Exported Duplicati job definition (no secrets) — see
[duplicati/README.md](duplicati/README.md). Empty until the duplicati
stack is first deployed and its job exported.

## License

[MIT](LICENSE)
