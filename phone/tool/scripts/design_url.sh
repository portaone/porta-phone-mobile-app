#!/usr/bin/env bash
# Print the link to the PortaPhone design canvas.
#
# Usage:
#   tool/scripts/design_url.sh
#
# The link is taken from the environment variable PORTAPHONE_DESIGN_URL, or else from the
# same key in phone/.env (see .env.example): this checkout's first, then the main checkout's,
# since a worktree made with `git worktree add` gets no .env of its own. It is never written
# into the repository, because the repository is mirrored publicly. Exits 1 with a message on
# stderr when the link is not configured, so a caller can skip the design step and say why.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILES=("$REPO_ROOT/.env")
# The main checkout: the folder that holds the common .git of this one, when it differs.
if common="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
  main_env="$(dirname "$common")/phone/.env"
  [ "$main_env" != "$REPO_ROOT/.env" ] && ENV_FILES+=("$main_env")
fi

url="${PORTAPHONE_DESIGN_URL:-}"
for env_file in "${ENV_FILES[@]}"; do
  [ -n "$url" ] && break
  [ -f "$env_file" ] || continue
  # grep finds nothing in an .env that lacks the key; that is "not configured", not a failure.
  url="$({ grep -E '^(export[[:space:]]+)?PORTAPHONE_DESIGN_URL=' "$env_file" || true; } | head -1 \
    | cut -d '=' -f2- | tr -d '"' | tr -d "'")"
done

if [ -z "$url" ]; then
  echo "PORTAPHONE_DESIGN_URL is not set (environment or ${ENV_FILES[*]})" >&2
  exit 1
fi
echo "$url"
