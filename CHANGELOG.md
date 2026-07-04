# Changelog

All notable changes to this repository are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) ·
Versioning: [SemVer](https://semver.org/).

## [Unreleased]

### Added

- Script suite: deploy/rollback with flock serialization and
  last-known-good tracking, health-check (container + HTTP gate),
  smoke-test, pre-backup export with per-stack dump hooks, backup
  verification (canary restore), single-stack restore, update-check,
  prune, disk-health, cron installer.
- Workflows: reusable-validate and reusable-deploy (`workflow_call`),
  own ci, self-clone sync, nightly validation + Trivy, weekly backup
  verification with alert issue, weekly update-report issue.
