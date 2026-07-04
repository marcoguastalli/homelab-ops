#!/usr/bin/env bash
# pre-backup-export.sh — runs nightly BEFORE Duplicati (cron, see
# maintenance/install-schedules.sh). Two jobs:
#
# 1. Consistent dumps: any stack may ship an executable dump.sh in its
#    stack directory; it must write into ${DATA_ROOT}/<stack>/dumps/.
#    Raw copies of live databases are not valid backups (STD-002 rule 11).
# 2. State manifests + backup canary into ${STATE_DIR}, so a restore
#    knows exactly what was running, and verify-backup.sh has a fresh
#    file with a known checksum to restore and compare.

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="pre-backup"

# --- 1. Per-stack consistent dumps ---------------------------------------------
for repo in homelab-infrastructure homelab-services; do
  repo_path="${REPOS_DIR}/${repo}"
  [[ -d $repo_path ]] || continue
  for dump in "$repo_path"/*/dump.sh; do
    [[ -x $dump ]] || continue
    stack="$(basename "$(dirname "$dump")")"
    log "running dump for ${stack}"
    if "$dump"; then
      log "dump OK: ${stack}"
    else
      warn "dump FAILED: ${stack} — backup will contain stale/no dump"
    fi
  done
done

# --- 2. Manifests -----------------------------------------------------------------
manifest_dir="${STATE_DIR}/manifests"
install -d "$manifest_dir"

docker ps --format '{{.Names}}\t{{.Image}}\t{{.Status}}' \
  >"${manifest_dir}/containers.tsv"
docker images --format '{{.Repository}}:{{.Tag}}\t{{.ID}}' \
  | grep -v '<none>' >"${manifest_dir}/images.tsv" || true
docker network ls --format '{{.Name}}' >"${manifest_dir}/networks.txt"
log "manifests written to ${manifest_dir}"

# --- 3. Backup canary ---------------------------------------------------------------
canary="${STATE_DIR}/backup-canary.txt"
date -u +%Y-%m-%dT%H:%M:%SZ >"$canary"
sha256sum "$canary" | awk '{print $1}' >"${canary}.sha256"
log "canary refreshed"
