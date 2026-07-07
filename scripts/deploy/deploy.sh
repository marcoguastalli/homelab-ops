#!/usr/bin/env bash
# deploy.sh <repo> <stack> [git-ref]
#
# The only path to production (homelab-docs architecture/009). Checks out
# the exact ref in the repo's clone under /srv/homelab/repos, validates
# the stack against its real secrets, deploys it, health-checks it, and
# records the SHA as last-known-good on success. Idempotent; serialized
# via the deploy lock. Designed to work without GitHub (local git state).
#
# A stack is either a compose stack (compose.yaml) or a script stack
# (executable apply.sh, e.g. infrastructure/networks). A compose stack
# may additionally ship an executable prepare.sh: an idempotent
# pre-deploy hook run before render/pull/up (host-side prep like
# creating bind-mount dirs with the right ownership).

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="deploy"

usage() {
  cat <<'EOF'
Usage: deploy.sh <repo> <stack> [git-ref]

  repo     homelab-infrastructure | homelab-services
  stack    stack directory name inside the repo (e.g. traefik, monitoring)
  git-ref  commit/tag/branch to deploy (default: origin/main after fetch)

Examples:
  deploy.sh homelab-infrastructure traefik
  deploy.sh homelab-services monitoring v1.2.0
EOF
}

main() {
  if [[ $# -lt 2 || $# -gt 3 ]]; then
    usage >&2
    die "expected 2 or 3 arguments, got $#"
  fi
  local repo="$1" stack="$2" ref="${3:-origin/main}"

  local dir
  dir="$(repo_dir "$repo")"

  acquire_deploy_lock

  # Pin the exact commit: reproducible deploys, and the recorded SHA is a
  # valid rollback target forever.
  git -C "$dir" fetch --quiet origin
  git -C "$dir" checkout --quiet --detach "$ref"
  local sha
  sha="$(git -C "$dir" rev-parse HEAD)"
  log "deploying ${repo}/${stack} at ${sha}"

  local stack_dir="${dir}/${stack}"
  [[ -d $stack_dir ]] || die "no stack directory ${stack_dir} at ${ref}"

  # Ordering guard: services need the shared networks (and Traefik) first.
  if [[ $repo == "homelab-services" ]]; then
    docker network inspect net_proxy >/dev/null 2>&1 \
      || die "net_proxy missing — deploy homelab-infrastructure first"
  fi

  # Script stack: delegated entirely to the stack's own apply.sh.
  if [[ ! -f ${stack_dir}/compose.yaml ]]; then
    if [[ -x ${stack_dir}/apply.sh ]]; then
      log "script stack — running apply.sh"
      "${stack_dir}/apply.sh"
      printf '%s\n' "$sha" >"${STATE_DIR}/${stack}.deployed"
      log "OK: ${stack} applied at ${sha}"
      return 0
    fi
    die "${stack_dir} has neither compose.yaml nor executable apply.sh"
  fi

  # Compose stack: real-secrets render check, pull, up, health gate.
  local secrets="${SECRETS_DIR}/${stack}.env"
  if [[ ! -f $secrets ]]; then
    die "missing ${secrets} — create it from ${stack}/.env.example (see RB-002)"
  fi

  # Optional pre-deploy hook: host-side prep the containers cannot do
  # themselves — e.g. bind-mount dirs that must pre-exist with a specific
  # uid (Docker creates missing ones root:root, and non-root images then
  # crash-loop on "permission denied"). Must be idempotent.
  if [[ -x ${stack_dir}/prepare.sh ]]; then
    log "running prepare.sh"
    "${stack_dir}/prepare.sh"
  fi

  compose "$stack_dir" "$secrets" config -q \
    || die "compose config failed with real secrets — check ${secrets}"
  compose "$stack_dir" "$secrets" pull --quiet
  # --force-recreate: git checkout replaces bind-mounted config files
  # with new inodes; a running container keeps the old one, and plain
  # `up` won't recreate while the compose spec is unchanged — config-only
  # deploys would silently never converge (seen live: pihole kept the
  # old 99-kirito.conf). A deploy only runs when the stack dir changed,
  # so recreating is (almost) never gratuitous.
  compose "$stack_dir" "$secrets" up -d --remove-orphans --force-recreate

  if ! "${OPS_DIR}/scripts/checks/health-check.sh" "$stack"; then
    die "health check failed for ${stack} — run rollback.sh ${repo} ${stack}"
  fi

  printf '%s\n' "$sha" >"${STATE_DIR}/${stack}.deployed"
  log "OK: ${stack} deployed and healthy at ${sha}"
}

main "$@"
