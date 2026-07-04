#!/usr/bin/env bash
# install-schedules.sh — installs the homelab user's crontab for the
# on-Pi schedules that must not depend on GitHub being reachable:
#
#   02:30 nightly  pre-backup-export.sh  (dumps + manifests + canary,
#                                         BEFORE Duplicati's 03:00 run)
#   Sun 05:00      disk-health.sh
#   Sun 06:00      prune.sh
#
# GitHub-dependent schedules (nightly validation, backup verification,
# update report) live in .github/workflows/, not here. Idempotent:
# rewrites the managed block, preserves any other crontab entries.

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="schedules"

marker_begin="# BEGIN HOMELAB-OPS SCHEDULES"
marker_end="# END HOMELAB-OPS SCHEDULES"
ops_on_pi="${REPOS_DIR}/homelab-ops"

block="$(
  cat <<EOF
${marker_begin}
30 2 * * * ${ops_on_pi}/scripts/backup/pre-backup-export.sh >>${STATE_DIR}/cron.log 2>&1
0 5 * * 0 ${ops_on_pi}/scripts/maintenance/disk-health.sh >>${STATE_DIR}/cron.log 2>&1
0 6 * * 0 ${ops_on_pi}/scripts/maintenance/prune.sh >>${STATE_DIR}/cron.log 2>&1
${marker_end}
EOF
)"

current="$(crontab -l 2>/dev/null || true)"
without_block="$(sed "/${marker_begin}/,/${marker_end}/d" <<<"$current")"
printf '%s\n%s\n' "$without_block" "$block" | sed '/^$/d' | crontab -

log "crontab installed for $(whoami):"
crontab -l | sed 's/^/  /'
