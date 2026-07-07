#!/usr/bin/env bash
# health-check.sh <stack> [timeout-seconds]
#
# The deploy gate: waits until every container of the stack is running
# and (when a healthcheck is defined — STD-002 makes it mandatory)
# healthy. If the stack exposes a Traefik router, also makes an HTTPS
# request through Traefik and accepts 2xx/3xx/401 only (302/401 from
# Authelia are success; 404 means Traefik has no route = failure).

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="health"

main() {
  [[ $# -ge 1 && $# -le 2 ]] || die "usage: health-check.sh <stack> [timeout-seconds]"
  local stack="$1" timeout="${2:-120}"

  local deadline=$((SECONDS + timeout))
  local ids
  ids="$(docker ps -aq --filter "label=com.docker.compose.project=${stack}")"
  [[ -n $ids ]] || die "no containers found for project '${stack}'"

  # --- Container state gate ---------------------------------------------------
  local pending
  while true; do
    pending=""
    local id state
    for id in $ids; do
      state="$(docker inspect -f \
        '{{.Name}} {{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' \
        "$id")"
      case "$state" in
        *" running healthy" | *" running none") ;;
        *) pending+="${state}  " ;;
      esac
    done
    if [[ -z $pending ]]; then
      log "all containers of '${stack}' are running and healthy"
      break
    fi
    if ((SECONDS >= deadline)); then
      die "timeout after ${timeout}s — not healthy: ${pending}"
    fi
    sleep 5
  done

  # --- HTTP gate through Traefik (only for stacks that opted in) ---------------
  local rule host code
  rule="$(docker ps -q --filter "label=com.docker.compose.project=${stack}" \
    | xargs -r docker inspect \
    | jq -r '.[].Config.Labels
        | to_entries[]
        | select(.key | test("^traefik\\.http\\.routers\\..*\\.rule$"))
        | .value' \
    | head -n 1)"
  # shellcheck disable=SC2016  # the backticks are Traefik rule syntax, not expansion
  host="$(sed -nE 's/.*Host\(`([^`]+)`\).*/\1/p' <<<"$rule")"

  if [[ -z $host ]]; then
    log "no Traefik router on '${stack}' — skipping HTTP gate"
    return 0
  fi
  if ! docker ps --format '{{.Names}}' | grep -qx traefik; then
    warn "Traefik not running — skipping HTTP gate for ${host}"
    return 0
  fi

  # The host resolver deliberately does not know *.kirito.com
  # (split-horizon lives in Pi-hole) — resolve to loopback explicitly.
  # -k: the platform cert is self-signed (homelab-docs ADR-011).
  code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 15 \
    --resolve "${host}:443:127.0.0.1" "https://${host}/" || echo 000)"
  if [[ $code =~ ^[23][0-9][0-9]$ || $code == 401 ]]; then
    log "HTTP gate OK: https://${host}/ -> ${code}"
  else
    die "HTTP gate FAILED: https://${host}/ -> ${code}"
  fi
}

main "$@"
