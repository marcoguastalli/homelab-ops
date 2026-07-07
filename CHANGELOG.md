# Changelog

All notable changes to this repository are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) ·
Versioning: [SemVer](https://semver.org/).

## [Unreleased]

## [1.0.0] - 2026-07-07

### Added

- Script suite: deploy/rollback with flock serialization and
  last-known-good tracking, health-check (container + HTTP gate),
  smoke-test, pre-backup export with per-stack dump hooks, backup
  verification (canary restore), single-stack restore, update-check,
  prune, disk-health, cron installer.
- Workflows: reusable-validate and reusable-deploy (`workflow_call`),
  own ci, self-clone sync, nightly validation + Trivy, weekly backup
  verification with alert issue, weekly update-report issue.
- `prepare.sh` pre-deploy hook: compose stacks can ship idempotent
  host-side prep (e.g. bind-mount dirs that must pre-exist with a
  specific uid) that deploy.sh runs before render/pull/up.

### Fixed

- deploy.sh passes `--force-recreate`: git checkout swaps bind-mounted
  config files to new inodes, so config-only deploys reported OK while
  running containers kept the old file.
- smoke-test.sh no longer false-fails script stacks (`networks`,
  `tls`) — stacks without a compose.yaml are skipped, not required to
  have running containers.
