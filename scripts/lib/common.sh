#!/usr/bin/env bash
# Shared helpers for all homelab-ops scripts. Source this, don't execute it.
# Target: bash 5.x on Raspberry Pi OS (the platform host).

set -Eeuo pipefail

OPS_LOG_PREFIX="${OPS_LOG_PREFIX:-ops}"

# The host contract from homelab-bootstrap (homelab-docs architecture/002).
HOMELAB_ROOT="${HOMELAB_ROOT:-/srv/homelab}"
REPOS_DIR="${REPOS_DIR:-${HOMELAB_ROOT}/repos}"
SECRETS_DIR="${SECRETS_DIR:-${HOMELAB_ROOT}/secrets}"
STATE_DIR="${STATE_DIR:-${HOMELAB_ROOT}/state}"
DATA_ROOT="${DATA_ROOT:-${HOMELAB_ROOT}/data}"
export DATA_ROOT

log() { printf '[%s] %s\n' "$OPS_LOG_PREFIX" "$*"; }

warn() { printf '[%s] WARN: %s\n' "$OPS_LOG_PREFIX" "$*" >&2; }

die() {
  printf '[%s] ERROR: %s\n' "$OPS_LOG_PREFIX" "$*" >&2
  exit 1
}

on_error() {
  local exit_code=$?
  printf '[%s] ERROR: %s failed at line %s: %s (exit %s)\n' \
    "$OPS_LOG_PREFIX" "${BASH_SOURCE[1]:-?}" "${BASH_LINENO[0]:-?}" \
    "$BASH_COMMAND" "$exit_code" >&2
}
trap on_error ERR

# acquire_deploy_lock — serialize all mutating operations on the platform.
# Blocks up to 10 minutes (a slow image pull ahead of us is normal), then
# gives up. The lock lives in STATE_DIR because the homelab user owns it;
# it is released automatically when the process exits.
acquire_deploy_lock() {
  local lock="${STATE_DIR}/deploy.lock"
  exec 9>"$lock"
  if ! flock -w 600 9; then
    die "could not acquire ${lock} within 10 minutes — another deploy stuck?"
  fi
  log "deploy lock acquired"
}

# repo_dir <repo> — resolve and validate a deployable repo clone.
repo_dir() {
  local repo="$1" dir
  case "$repo" in
    homelab-infrastructure | homelab-services) ;;
    *) die "unknown repo '${repo}' (expected homelab-infrastructure or homelab-services)" ;;
  esac
  dir="${REPOS_DIR}/${repo}"
  [[ -d ${dir}/.git ]] || die "missing clone ${dir} — run bootstrap stage 60"
  printf '%s\n' "$dir"
}

# compose <stack-dir> <secrets-file> <args…> — docker compose with the
# platform's standard flags.
compose() {
  local stack_dir="$1" secrets="$2"
  shift 2
  docker compose --project-directory "$stack_dir" --env-file "$secrets" "$@"
}
