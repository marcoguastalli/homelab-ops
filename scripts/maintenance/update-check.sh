#!/usr/bin/env bash
# update-check.sh [repo-dir…]
#
# Powers the weekly update report (ADR-014: manual updates, automated
# reporting). Scans compose files for pinned images, queries each
# registry with skopeo, and prints a markdown table of newer semver-ish
# tags. Exit 0 always — reporting, not gating.
#
# Default scan roots: the platform clones under /srv/homelab/repos.
# In CI, pass checked-out repo paths as arguments instead.

set -Eeuo pipefail
OPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${OPS_DIR}/scripts/lib/common.sh"
OPS_LOG_PREFIX="update-check"

command -v skopeo >/dev/null 2>&1 || die "skopeo not installed"

roots=("$@")
if [[ ${#roots[@]} -eq 0 ]]; then
  roots=("${REPOS_DIR}/homelab-infrastructure" "${REPOS_DIR}/homelab-services")
fi

# Collect unique image refs from all compose files.
refs="$(
  for root in "${roots[@]}"; do
    [[ -d $root ]] || continue
    find "$root" -maxdepth 2 -name compose.yaml -print0 \
      | xargs -0 grep -h -E '^\s+image:' 2>/dev/null || true
  done \
    | sed -E 's/.*image:\s*"?([^"]+)"?\s*$/\1/' \
    | sort -u
)"

if [[ -z $refs ]]; then
  echo "_No pinned images found (no compose stacks yet)._"
  exit 0
fi

echo "| Image | Pinned | Newer tags (semver-sorted, top 3) |"
echo "|---|---|---|"

while IFS= read -r ref; do
  image="${ref%%:*}"
  tag="${ref##*:}"
  # Normalize docker hub shorthand for skopeo.
  case "$image" in
    */*) full="docker://${image}" ;;
    *) full="docker://docker.io/library/${image}" ;;
  esac

  newer="$(skopeo list-tags "$full" 2>/dev/null \
    | jq -r '.Tags[]' \
    | grep -E '^v?[0-9]+(\.[0-9]+)+$' \
    | sort -Vu \
    | awk -v cur="$tag" '$0 == cur {found=1; next} found' \
    | tail -n 3 \
    | paste -sd ', ' - || true)"

  if [[ -z $newer ]]; then
    newer="_up to date (or tag scheme not semver)_"
  fi
  echo "| \`${image}\` | \`${tag}\` | ${newer} |"
done <<<"$refs"
