#!/usr/bin/env bash
# verify-backup.sh — weekly proof that the backup is restorable
# (homelab-docs ADR-007: an unverified backup is a hope, not a backup).
#
# Restores the canary file (refreshed nightly by pre-backup-export.sh)
# from the LATEST backup version into a temp dir and compares checksums.
# Also fails if the newest backup files on the target are older than 26h.
#
# Needs /srv/homelab/secrets/duplicati.env with:
#   DUPLICATI_URL="file:///backup/homelab"   # as seen INSIDE the container
#   DUPLICATI_PASSPHRASE="…"
#   DUPLICATI_IMAGE="duplicati/duplicati:2.1.0.5"
#   BACKUP_TARGET_DIR="/mnt/backup/homelab"  # host path of the backup set

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="verify-backup"

secrets="${SECRETS_DIR}/duplicati.env"
[[ -f $secrets ]] || die "missing ${secrets} — see header of this script"
# shellcheck source=/dev/null
source "$secrets"
: "${DUPLICATI_URL:?}" "${DUPLICATI_PASSPHRASE:?}" "${DUPLICATI_IMAGE:?}" "${BACKUP_TARGET_DIR:?}"

# --- Freshness: newest backup volume must be < 26h old --------------------------
[[ -d $BACKUP_TARGET_DIR ]] || die "backup target ${BACKUP_TARGET_DIR} not found — pendrive unmounted?"
newest="$(find "$BACKUP_TARGET_DIR" -type f -mmin -1560 | head -n 1)"
[[ -n $newest ]] || die "no backup file newer than 26h in ${BACKUP_TARGET_DIR} — nightly backup broken?"
log "freshness OK (recent files exist on target)"

# --- Canary restore ----------------------------------------------------------------
canary="${STATE_DIR}/backup-canary.txt"
expected="$(<"${canary}.sha256")"

restore_dir="$(mktemp -d)"
cleanup() { rm -rf "$restore_dir"; }
trap cleanup EXIT

log "restoring canary from latest backup version"
docker run --rm \
  -v "$(dirname "$BACKUP_TARGET_DIR"):/backup:ro" \
  -v "${restore_dir}:/restore" \
  "$DUPLICATI_IMAGE" \
  duplicati-cli restore "$DUPLICATI_URL" "${canary#/}" \
  --restore-path=/restore \
  --passphrase="$DUPLICATI_PASSPHRASE" \
  --dont-read-manifests=false >/dev/null

restored="$(find "$restore_dir" -name 'backup-canary.txt' | head -n 1)"
[[ -n $restored ]] || die "canary not found in restore output"

actual="$(sha256sum "$restored" | awk '{print $1}')"
if [[ $actual == "$expected" ]]; then
  log "VERIFY OK: canary restored, checksum matches (${actual:0:12}…)"
else
  die "VERIFY FAILED: checksum mismatch — backup may be corrupt (expected ${expected:0:12}…, got ${actual:0:12}…)"
fi
