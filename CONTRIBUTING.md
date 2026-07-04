# Contributing

Workflow and conventions are defined centrally in
[homelab-docs](https://github.com/marcoguastalli/homelab-docs):
[STD-005 shell standards](https://github.com/marcoguastalli/homelab-docs/blob/main/standards/STD-005-shell-coding-standards.md),
[STD-006 commits & branches](https://github.com/marcoguastalli/homelab-docs/blob/main/standards/STD-006-commit-and-branch-conventions.md).

Repo-specific rules:

1. The script CLIs listed in the README are **contracts**
   ([architecture/002](https://github.com/marcoguastalli/homelab-docs/blob/main/architecture/002-repository-model.md)):
   changing arguments/behavior needs an ADR, a major version bump, and
   migration notes in the consuming repos.
2. Reusable workflows are consumed cross-repo at `@main` — treat their
   inputs/outputs as contracts too.
3. Every script: `set -Eeuo pipefail`, sources `scripts/lib/common.sh`,
   shellcheck-clean, `shfmt -i 2 -bn -ci`, idempotent, works without
   GitHub reachable.
