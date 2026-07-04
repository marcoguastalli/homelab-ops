#!/usr/bin/env bash
# restore-stack.sh <repo> <stack> [--yes]
#
# Executable form of RB-003 (restore a single service): stop the stack,
# move its data aside, restore ${DATA_ROOT}/<stack> from the latest
# backup, fix ownership, redeploy, health-check. Asks for confirmation
# unless --yes. Uses the same duplicati.env as verify-backup.sh.

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="restore"

main() {
  [[ $# -ge 2 && $# -le 3 ]] || die "usage: restore-stack.sh <repo> <stack> [--yes]"
  local repo="$1" stack="$2" confirm="${3:-}"

  local dir
  dir="$(repo_dir "$repo")"
  local stack_dir="${dir}/${stack}"
  [[ -d $stack_dir ]] || die "no stack directory ${stack_dir}"

  local secrets="${SECRETS_DIR}/duplicati.env"
  [[ -f $secrets ]] || die "missing ${secrets}"
  # shellcheck source=/dev/null
  source "$secrets"
  : "${DUPLICATI_URL:?}" "${DUPLICATI_PASSPHRASE:?}" "${DUPLICATI_IMAGE:?}" "${BACKUP_TARGET_DIR:?}"

  local data_dir="${DATA_ROOT}/${stack}"
  if [[ $confirm != "--yes" ]]; then
    warn "This will STOP '${stack}' and REPLACE ${data_dir} from the latest backup."
    read -rp "Type the stack name to continue: " answer
    [[ $answer == "$stack" ]] || die "aborted"
  fi

  acquire_deploy_lock

  # 1. Stop the stack.
  if [[ -f ${stack_dir}/compose.yaml ]]; then
    compose "$stack_dir" "${SECRETS_DIR}/${stack}.env" down
    log "stack stopped"
  fi

  # 2. Preserve the broken state (cheap insurance, delete after a few days).
  if [[ -d $data_dir ]]; then
    local broken
    broken="${data_dir}.broken.$(date +%F-%H%M)"
    mv "$data_dir" "$broken"
    log "current data preserved at ${broken}"
  fi
  install -d "$data_dir"

  # 3. Restore from the latest backup version.
  log "restoring ${data_dir} from latest backup"
  docker run --rm \
    -v "$(dirname "$BACKUP_TARGET_DIR"):/backup:ro" \
    -v "${DATA_ROOT}:/restore-root" \
    "$DUPLICATI_IMAGE" \
    duplicati-cli restore "$DUPLICATI_URL" "${data_dir#/}/*" \
    --restore-path="/restore-root/${stack}" \
    --passphrase="$DUPLICATI_PASSPHRASE" >/dev/null
  chown -R "$(id -u):$(id -g)" "$data_dir" 2>/dev/null || true
  log "restore complete"

  # 4. Redeploy at the recorded last-good ref and health-check.
  "${OPS_DIR}/scripts/deploy/rollback.sh" "$repo" "$stack"
}

main "$@"
