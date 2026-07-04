#!/usr/bin/env bash
# rollback.sh <repo> <stack> [git-ref]
#
# Redeploys a stack at its last-known-good SHA (recorded by deploy.sh on
# every successful deploy), or at an explicit ref. A rollback IS a deploy
# — same validation, same health gate — so this is a thin wrapper.

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="rollback"

main() {
  if [[ $# -lt 2 || $# -gt 3 ]]; then
    die "usage: rollback.sh <repo> <stack> [git-ref]"
  fi
  local repo="$1" stack="$2" ref="${3:-}"

  if [[ -z $ref ]]; then
    local state_file="${STATE_DIR}/${stack}.deployed"
    [[ -f $state_file ]] || die "no recorded good SHA in ${state_file} — pass a git-ref explicitly"
    ref="$(<"$state_file")"
    log "rolling back ${repo}/${stack} to last-known-good ${ref}"
  else
    log "rolling back ${repo}/${stack} to explicit ref ${ref}"
  fi

  exec "${OPS_DIR}/scripts/deploy/deploy.sh" "$repo" "$stack" "$ref"
}

main "$@"
