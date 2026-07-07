#!/usr/bin/env bash
# smoke-test.sh — platform-wide sanity check. Used after maintenance
# windows (RB-006) and disaster recovery (RB-004). Checks only; changes
# nothing. Exit 0 = platform looks alive.

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="smoke"

FAILURES=0

check() {
  local desc="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    log "PASS: ${desc}"
  else
    warn "FAIL: ${desc}"
    FAILURES=$((FAILURES + 1))
  fi
}

# --- Docker plane -------------------------------------------------------------
check "docker daemon" docker info
check "net_proxy exists" docker network inspect net_proxy
check "net_monitoring exists" docker network inspect net_monitoring

# --- Every deployed stack is still fully up ------------------------------------
shopt -s nullglob
for state_file in "${STATE_DIR}"/*.deployed; do
  stack="$(basename "$state_file" .deployed)"
  # Script stacks (executable apply.sh, no compose.yaml — e.g. networks,
  # tls) deploy no containers; requiring one is a phantom failure.
  if [[ ! -f ${REPOS_DIR}/homelab-infrastructure/${stack}/compose.yaml &&
    ! -f ${REPOS_DIR}/homelab-services/${stack}/compose.yaml ]]; then
    log "SKIP: stack '${stack}' is a script stack (no containers)"
    continue
  fi
  check "stack '${stack}': all containers running" bash -c "
    ids=\$(docker ps -aq --filter label=com.docker.compose.project=${stack})
    [[ -n \$ids ]] || exit 1
    for id in \$ids; do
      [[ \$(docker inspect -f '{{.State.Status}}' \"\$id\") == running ]] || exit 1
    done
  "
done
shopt -u nullglob

# --- Ingress ---------------------------------------------------------------------
check "traefik listens on 443" bash -c \
  "curl -sk -o /dev/null --max-time 10 https://127.0.0.1/"

# --- Split-horizon DNS (Pi-hole answers with the LAN IP) ---------------------------
if command -v dig >/dev/null 2>&1; then
  check "pi-hole resolves *.kirito.com" bash -c \
    "dig +short +time=3 @127.0.0.1 home.kirito.com | grep -qE '^[0-9]+\.'"
else
  warn "SKIP: dig not installed (apt install dnsutils) — DNS check skipped"
fi

# --- Verdict ------------------------------------------------------------------------
if [[ $FAILURES -eq 0 ]]; then
  log "SMOKE TEST PASSED"
else
  die "${FAILURES} smoke check(s) FAILED"
fi
