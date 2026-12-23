#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${DOTAGENTS_DIR:-$(cd "$(dirname "$0")" && pwd)}"
command -v jq >/dev/null || { echo 'pull.sh requires jq' >&2; exit 1; }

collect_skills() {
  local lock="$HOME/.agents/.skill-lock.json"
  if [ -f "$lock" ]; then
    jq -r '.skills[] | .source | strings' "$lock"
  fi
}

collect_extensions() {
  local pi_settings="$HOME/.pi/agent/settings.json"
  local claude_plugins="$HOME/.claude/plugins/installed_plugins.json"
  local codex_config="${CODEX_HOME:-$HOME/.codex}/config.toml"
  local bun_packages="${BUN_INSTALL:-$HOME/.bun}/install/global/package.json"
  if [ -f "$pi_settings" ]; then
    jq -r '.packages[]? | if type == "object" then .source else . end | strings | "pi:" + .' "$pi_settings"
  fi
  if [ -f "$claude_plugins" ]; then
    jq -r '.plugins | to_entries[] | select(any(.value[]; .scope == "user")) | "claude:" + .key' "$claude_plugins"
  fi
  if [ -f "$codex_config" ]; then
    sed -nE 's/^[[:space:]]*\[plugins\."([^"]+)"\].*/codex:\1/p' "$codex_config"
  fi
  if command -v antigravity >/dev/null; then
    antigravity --list-extensions | sed -nE 's/^([[:alnum:]_-]+\.[[:alnum:]_.-]+)$/antigravity:\1/p'
  fi
  if [ -f "$bun_packages" ]; then
    jq -r '.dependencies // {} | keys[] | "npm:" + .' "$bun_packages"
  fi
  if command -v npm >/dev/null; then
    npm ls -g --depth=0 --json | jq -r '.dependencies // {} | keys[] | select(. != "npm" and . != "corepack") | "npm:" + .'
  fi
}

append_missing() {
  local name="$1" entries="$2" custom="$REPO_DIR/$1.custom.txt" missing
  touch "$custom"
  missing="$(awk 'FILENAME != "-" { sub(/#.*/, ""); gsub(/[[:space:]]/, ""); seen[$0] = 1; next }
    NF && !/[[:space:]#]/ && !seen[$0]++' "$REPO_DIR/$name.txt" "$custom" - <<< "$entries" | sort)"
  if [ -n "$missing" ]; then
    if [ -s "$custom" ] && [ -n "$(tail -c 1 "$custom")" ]; then printf '\n' >> "$custom"; fi
    printf '%s\n' "$missing" >> "$custom"
    printf 'Added to %s:\n%s\n' "$custom" "$missing"
  else
    echo "No new $name found."
  fi
}

skills="$(collect_skills)"
extensions="$(collect_extensions)"
append_missing skills "$skills"
append_missing extensions "$extensions"
