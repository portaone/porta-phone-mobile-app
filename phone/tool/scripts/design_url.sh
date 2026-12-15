#!/usr/bin/env bash
# Print the link to the PortaPhone design canvas.
#
# Usage:
#   tool/scripts/design_url.sh
#
# The link is taken from the environment variable PORTAPHONE_DESIGN_URL, or else from the
# same key in phone/.env (see .env.example). It is never written into the repository,
# because the repository is mirrored publicly. Exits 1 with a message on stderr when the
# link is not configured, so a caller can skip the design step and say why.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="$REPO_ROOT/.env"

url="${PORTAPHONE_DESIGN_URL:-}"
if [ -z "$url" ] && [ -f "$ENV_FILE" ]; then
  # grep finds nothing in an .env that lacks the key; that is "not configured", not a failure.
  url="$({ grep -E '^(export[[:space:]]+)?PORTAPHONE_DESIGN_URL=' "$ENV_FILE" || true; } | head -1 \
    | cut -d '=' -f2- | tr -d '"' | tr -d "'")"
fi

if [ -z "$url" ]; then
  echo "PORTAPHONE_DESIGN_URL is not set (environment or $ENV_FILE)" >&2
  exit 1
fi
echo "$url"
