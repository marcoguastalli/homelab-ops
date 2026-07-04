#!/usr/bin/env bash
# disk-health.sh — SSD and filesystem health for the Pi. Exit non-zero
# on any finding, so cron/CI can alert. Complements the Prometheus disk
# alerts (this also covers SMART, which node-exporter does not by default).

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="disk-health"

FAILURES=0
THRESHOLD="${DISK_USAGE_THRESHOLD:-80}"

# --- Filesystem usage ------------------------------------------------------------
while IFS= read -r line; do
  usage="$(awk '{print $5}' <<<"$line" | tr -d '%')"
  mount="$(awk '{print $6}' <<<"$line")"
  if ((usage >= THRESHOLD)); then
    warn "usage ${usage}% >= ${THRESHOLD}% on ${mount}"
    FAILURES=$((FAILURES + 1))
  else
    log "usage OK: ${usage}% on ${mount}"
  fi
done < <(df -P /srv/homelab /mnt/backup 2>/dev/null | tail -n +2)

# --- SMART health (NVMe SSD) --------------------------------------------------------
if command -v smartctl >/dev/null 2>&1; then
  for dev in /dev/nvme0n1 /dev/sda; do
    [[ -e $dev ]] || continue
    if smartctl -H "$dev" | grep -qiE 'PASSED|result: ok'; then
      log "SMART OK: ${dev}"
    else
      warn "SMART FAILED (or unreadable): ${dev}"
      FAILURES=$((FAILURES + 1))
    fi
  done
else
  warn "smartctl not installed — SMART check skipped"
fi

# --- Verdict --------------------------------------------------------------------------
if [[ $FAILURES -eq 0 ]]; then
  log "disk health OK"
else
  die "${FAILURES} disk-health finding(s)"
fi
