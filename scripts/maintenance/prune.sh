#!/usr/bin/env bash
# prune.sh — safe Docker housekeeping: dangling images and build cache
# only. Never touches stopped containers, named/bound data, or tagged
# images (a rollback may need the previous pin's image).

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="prune"

log "pruning dangling images"
docker image prune -f

log "pruning build cache"
docker builder prune -f

log "disk usage after prune:"
docker system df
