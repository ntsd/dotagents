#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${DOTAGENTS_DIR:-$HOME/dotagents}"
SKILLS_FILE="$REPO_DIR/skills.txt"
SKILLS_CUSTOM_FILE="$REPO_DIR/skills.custom.txt"
EXT_FILE="$REPO_DIR/extensions.txt"
EXT_CUSTOM_FILE="$REPO_DIR/extensions.custom.txt"

SKILLS_STATE_FILE="$HOME/.agents/.dotagents-managed-skills"
EXT_STATE_FILE="$HOME/.agents/.dotagents-managed-extensions"
SHARED_SKILLS_DIR="$HOME/.agents/skills"

# Pick bunx if available, otherwise npx
if command -v bunx >/dev/null 2>&1; then
  RUNNER=(bunx)
elif command -v npx >/dev/null 2>&1; then
  RUNNER=(npx)
else
  echo "Error: Neither bunx nor npx found. Install Node.js or Bun first." >&2
  exit 1
fi

mkdir -p "$HOME/.agents" "$SHARED_SKILLS_DIR"   "$HOME/.pi/agent" "$HOME/.claude" "$HOME/.codex" "$HOME/.gemini/antigravity"
touch "$SKILLS_STATE_FILE" "$EXT_STATE_FILE"

echo "==> 1. Pulling latest dotagents..."
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" pull --ff-only
fi

echo "==> 2. Re-linking local custom skills & configs..."
link_item() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  [ -e "$dst" ] && [ ! -L "$dst" ] && mv "$dst" "${dst}.bak.$(date +%s)"
  ln -sfn "$src" "$dst"
}

# Symlink all 4 agents to the shared ~/.agents/skills hub
for agent_skills in   "$HOME/.pi/agent/skills"   "$HOME/.claude/skills"   "$HOME/.codex/skills"   "$HOME/.gemini/antigravity/skills"; do
  link_item "$SHARED_SKILLS_DIR" "$agent_skills"
done

# Symlink your tracked skills (skills/*) and gitignored private skills (custom/skills/*)
for skills_root in "$REPO_DIR/skills" "$REPO_DIR/custom/skills"; do
  [ -d "$skills_root" ] || continue
  for skill_path in "$skills_root"/*; do
    [ -e "$skill_path" ] || continue
    skill_name="$(basename "$skill_path")"
    link_item "$skill_path" "$SHARED_SKILLS_DIR/$skill_name"
  done
done

# Global instructions: merge AGENTS.md + AGENTS.custom.md if custom exists
AGENTS_OUT="$HOME/.agents/AGENTS.md"
if [ -f "$REPO_DIR/AGENTS.md" ] && [ -f "$REPO_DIR/AGENTS.custom.md" ]; then
  cat "$REPO_DIR/AGENTS.md" <(printf "\n\n") "$REPO_DIR/AGENTS.custom.md" > "$AGENTS_OUT"
  AGENTS_SRC="$AGENTS_OUT"
elif [ -f "$REPO_DIR/AGENTS.custom.md" ]; then
  AGENTS_SRC="$REPO_DIR/AGENTS.custom.md"
elif [ -f "$REPO_DIR/AGENTS.md" ]; then
  AGENTS_SRC="$REPO_DIR/AGENTS.md"
else
  AGENTS_SRC=""
fi

if [ -n "$AGENTS_SRC" ]; then
  link_item "$AGENTS_SRC" "$HOME/.pi/agent/AGENTS.md"
  link_item "$AGENTS_SRC" "$HOME/.claude/CLAUDE.md"
  link_item "$AGENTS_SRC" "$HOME/.codex/AGENTS.md"
  link_item "$AGENTS_SRC" "$HOME/.gemini/antigravity/AGENTS.md"
fi

# Helper to prefer <name>.custom.<ext> over <name>.<ext>
link_with_custom() {
  local src_dir="$1" file="$2" dst="$3"
  local base="${file%.*}"
  local ext="${file##*.}"
  local custom_file="$src_dir/${base}.custom.${ext}"
  local default_file="$src_dir/$file"
  if [ -f "$custom_file" ]; then
    echo "  [custom] using ${base}.custom.${ext}"
    link_item "$custom_file" "$dst"
  elif [ -f "$default_file" ]; then
    link_item "$default_file" "$dst"
  fi
}

# Pi-specific configs
link_with_custom "$REPO_DIR/pi" "models.json" "$HOME/.pi/agent/models.json"
link_with_custom "$REPO_DIR/pi" "settings.json" "$HOME/.pi/agent/settings.json"
for item in extensions prompts; do
  [ -e "$REPO_DIR/pi/$item" ] && link_item "$REPO_DIR/pi/$item" "$HOME/.pi/agent/$item"
done

# Codex-specific configs
link_with_custom "$REPO_DIR/codex" "config.toml" "$HOME/.codex/config.toml"

# Claude Code-specific configs
link_with_custom "$REPO_DIR/claude" "settings.json" "$HOME/.claude/settings.json"

# Antigravity-specific configs
link_with_custom "$REPO_DIR/antigravity" "mcp_config.json" "$HOME/.gemini/antigravity/mcp_config.json"

echo "==> 3. Syncing public skills (skills.txt + skills.custom.txt)..."
DESIRED_SKILLS="$(mktemp)"
CURRENT_SKILLS="$(mktemp)"
DESIRED_EXTS="$(mktemp)"
CURRENT_EXTS="$(mktemp)"
trap 'rm -f "$DESIRED_SKILLS" "$CURRENT_SKILLS" "$DESIRED_EXTS" "$CURRENT_EXTS"' EXIT

{
  [ -f "$SKILLS_FILE" ] && cat "$SKILLS_FILE"
  [ -f "$SKILLS_CUSTOM_FILE" ] && cat "$SKILLS_CUSTOM_FILE"
} | sed 's/#.*//' | tr -d '[:space:]' | sed '/^$/d' | sort -u > "$DESIRED_SKILLS"

sort -u "$SKILLS_STATE_FILE" > "$CURRENT_SKILLS"

comm -23 "$CURRENT_SKILLS" "$DESIRED_SKILLS" | while read -r removed; do
  [ -z "$removed" ] && continue
  echo "  [skill remove] $removed"
  "${RUNNER[@]}" skills remove "$removed" -g -y || echo "  (warning: failed to remove $removed)"
done

comm -13 "$CURRENT_SKILLS" "$DESIRED_SKILLS" | while read -r added; do
  [ -z "$added" ] && continue
  echo "  [skill add] $added"
  "${RUNNER[@]}" skills add "$added" -g -y
done

cp "$DESIRED_SKILLS" "$SKILLS_STATE_FILE"

echo "==> 4. Syncing extensions/plugins (extensions.txt + extensions.custom.txt)..."
{
  [ -f "$EXT_FILE" ] && cat "$EXT_FILE"
  [ -f "$EXT_CUSTOM_FILE" ] && cat "$EXT_CUSTOM_FILE"
} | sed 's/#.*//' | tr -d '[:space:]' | sed '/^$/d' | sort -u > "$DESIRED_EXTS"

sort -u "$EXT_STATE_FILE" > "$CURRENT_EXTS"

manage_ext() {
  local action="$1" entry="$2"
  local kind="${entry%%:*}"
  local pkg="${entry#*:}"
  if [ "$kind" = "$entry" ] || [ -z "$pkg" ]; then
    echo "  (skipping invalid extension entry: $entry)"
    return 0
  fi
  echo "  [ext $action] $kind:$pkg"
  case "$kind" in
    pi)
      if command -v pi >/dev/null 2>&1; then
        [ "$action" = "add" ] && (pi install "$pkg" || true)
        [ "$action" = "remove" ] && (pi uninstall "$pkg" || true)
      else
        echo "  (pi CLI not found)"
      fi
      ;;
    claude)
      if command -v claude >/dev/null 2>&1; then
        [ "$action" = "add" ] && (claude plugin install "$pkg" || true)
        [ "$action" = "remove" ] && (claude plugin uninstall "$pkg" || true)
      else
        echo "  (claude CLI not found)"
      fi
      ;;
    codex)
      if command -v codex >/dev/null 2>&1; then
        [ "$action" = "add" ] && (codex plugin install "$pkg" || true)
        [ "$action" = "remove" ] && (codex plugin uninstall "$pkg" || true)
      else
        echo "  (codex CLI not found)"
      fi
      ;;
    antigravity)
      if command -v antigravity >/dev/null 2>&1; then
        [ "$action" = "add" ] && (antigravity --install-extension "$pkg" || true)
        [ "$action" = "remove" ] && (antigravity --uninstall-extension "$pkg" || true)
      else
        echo "  (antigravity CLI not found)"
      fi
      ;;
    npm)
      if command -v bun >/dev/null 2>&1; then
        [ "$action" = "add" ] && (bun add -g "$pkg" || true)
        [ "$action" = "remove" ] && (bun remove -g "$pkg" || true)
      elif command -v npm >/dev/null 2>&1; then
        [ "$action" = "add" ] && (npm i -g "$pkg" || true)
        [ "$action" = "remove" ] && (npm uninstall -g "$pkg" || true)
      fi
      ;;
    *)
      echo "  (unknown extension target: $kind)"
      ;;
  esac
}

comm -23 "$CURRENT_EXTS" "$DESIRED_EXTS" | while read -r removed; do
  [ -z "$removed" ] && continue
  manage_ext "remove" "$removed"
done

comm -13 "$CURRENT_EXTS" "$DESIRED_EXTS" | while read -r added; do
  [ -z "$added" ] && continue
  manage_ext "add" "$added"
done

cp "$DESIRED_EXTS" "$EXT_STATE_FILE"

echo "==> 5. Updating existing public skills..."
"${RUNNER[@]}" skills update || true

echo "==> 6. Updating Pi packages..."
if command -v pi >/dev/null 2>&1; then
  pi update || true
fi

echo "==> Sync complete."
