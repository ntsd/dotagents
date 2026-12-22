#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${DOTAGENTS_REPO:-https://github.com/ntsd/dotagents.git}"
REPO_DIR="${DOTAGENTS_DIR:-$HOME/dotagents}"

echo "==> Checking Pi CLI..."
if ! command -v pi >/dev/null 2>&1; then
  curl -fsSL https://pi.dev/install.sh | sh
fi

echo "==> Fetching dotagents..."
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" pull --ff-only
else
  git clone "$REPO_URL" "$REPO_DIR"
fi

chmod +x "$REPO_DIR/update.sh"
exec "$REPO_DIR/update.sh"
