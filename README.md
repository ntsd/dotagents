# dotagents

Single source of truth for cross-agent skills, extensions/plugins, global instructions, and **1-command machine bootstrap** across **Pi**, **Codex**, **Antigravity**, and **Claude Code**.

## Features

- **Cross-agent skill hub** — Symlinks `~/.agents/skills` into Pi (`~/.pi/agent/skills`), Claude Code (`~/.claude/skills`), Codex (`~/.codex/skills`), and Antigravity (`~/.gemini/antigravity/skills`).
- **Declarative public skills** — Manage public skill repos in `skills.txt` using `bunx skills` / `npx skills` (`add`, `update`, and automatic `remove` when deleted from the list).
- **Declarative extensions & plugins** — Manage Pi, Claude Code, Codex, Antigravity, and global `npm`/`bun` packages in `extensions.txt` with automatic install/uninstall syncing.
- **Private `.custom` overrides** — Gitignored machine-specific overrides for every config and list, with ready-to-copy templates inside `examples/`.
- **Cloud-friendly bootstrap** — Works via `git clone`, GitHub Releases tarball, or your own Cloudflare Pages/R2 URL (no `raw.githubusercontent.com` required).

## Quick Start

### Option A: GitHub Releases (recommended without raw URLs)
```bash
curl -fsSL https://github.com/ntsd/dotagents/releases/latest/download/dotagents.tar.gz | tar -xz -C "$HOME/dotagents"
bash "$HOME/dotagents/install.sh"
```

### Option B: Local clone
```bash
git clone https://github.com/ntsd/dotagents.git ~/dotagents
bash ~/dotagents/update.sh
```

## Updating & Syncing

Run `./pull.sh` **before the first sync** to capture existing installations (requires `jq`). It appends missing entries to `skills.custom.txt` and `extensions.custom.txt`, preserving comments and skipping entries already in either list. It does not install or remove anything.

It reads skill repositories from `~/.agents/.skill-lock.json`, Pi packages, Claude user plugins, Codex `[plugins."…"]` sections, Antigravity CLI extensions, and global Bun/npm packages (excluding npm itself and Corepack from npm). Review the lists before syncing: skill imports cover whole repositories, and global packages may include unrelated tools. Untracked skill folders and entries containing whitespace or `#` are not imported.

Run `update.sh` anytime to pull repo changes, re-link configs, add/remove public skills and extensions, update existing skills, and run `pi update`:

```bash
~/dotagents/update.sh
```

## Extensions & Plugins (`extensions.txt`)

One entry per line using the `<agent>:<package-or-repo>` format:

```text
pi:pi-localllm-provider
claude:@modelcontextprotocol/server-filesystem
codex:github:openai/codex-plugins
antigravity:my-org/antigravity-plugin
npm:@mariozechner/pi-coding-agent
```

Remove a line and run `~/dotagents/update.sh` to uninstall it.

## Repo Structure

```text
dotagents/
├── install.sh              # First-time bootstrap script
├── update.sh               # Syncs symlinks, skills, extensions, and Pi packages
├── skills.txt              # Public skill repos (bunx/npx skills)
├── extensions.txt          # Extensions/plugins for Pi, Claude, Codex, Antigravity
├── AGENTS.md               # Global instructions shared across all 4 agents
├── skills/                 # Your own tracked skills (SKILL.md folders)
├── pi/                     # Pi configs (models.json, settings.json, extensions/, prompts/)
├── codex/                  # Codex CLI config (config.toml)
├── claude/                 # Claude Code config (settings.json)
├── antigravity/            # Antigravity config (mcp_config.json)
├── examples/               # Copy-paste templates for every .custom override file
├── .gitignore              # Ignores *.custom, *.custom.*, and custom/
└── README.md
```

## Machine-Specific Overrides (`.custom`)

Copy any template from `examples/` to the matching path in the repo root—Git ignores all `*.custom`, `*.custom.*`, and `custom/` paths:

| Template in `examples/` | Copy To (gitignored) | Behavior |
| :--- | :--- | :--- |
| `examples/skills.custom.txt` | `skills.custom.txt` | Merged with `skills.txt` |
| `examples/extensions.custom.txt` | `extensions.custom.txt` | Merged with `extensions.txt` |
| `examples/AGENTS.custom.md` | `AGENTS.custom.md` | Appended after `AGENTS.md` |
| `examples/pi/models.custom.json` | `pi/models.custom.json` | Replaces `pi/models.json` |
| `examples/pi/settings.custom.json` | `pi/settings.custom.json` | Replaces `pi/settings.json` |
| `examples/codex/config.custom.toml` | `codex/config.custom.toml` | Replaces `codex/config.toml` |
| `examples/claude/settings.custom.json` | `claude/settings.custom.json` | Replaces `claude/settings.json` |
| `examples/antigravity/mcp_config.custom.json` | `antigravity/mcp_config.custom.json` | Replaces `antigravity/mcp_config.json` |
| `examples/custom/skills/my-private-skill/SKILL.md` | `custom/skills/<name>/SKILL.md` | Symlinked into `~/.agents/skills/<name>` |
