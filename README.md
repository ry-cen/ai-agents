# ai-agents

Private storage for my AI agent files: agent definitions, prompts, skills, and related configuration.

This repo is the source of truth. The live config locations are symlinks into it, so edits here take effect immediately (and edits made by the tools land here).

## Setting up a machine

```sh
git clone <this repo> ~/projects/ai-agents   # any path works
cd ~/projects/ai-agents
./install.sh --dry-run   # preview
./install.sh
```

`install.sh` is safe to re-run. It:

- symlinks each entry in the table below into place, creating `~/.claude`, `~/.codex` and `~/.agents` if needed;
- moves anything already at a target to `<path>.bak-<timestamp>`, except tool-managed state the repo gitignores (such as `~/.claude/skills/synced`), which it moves into the repo copy so it keeps working;
- merges `claude/settings.shared.json` (status line, context-checkpoint hook, plugins) into `~/.claude/settings.json`, keeping every other local setting and any local hooks. Needs `jq`;
- adds each marketplace listed under `extraKnownMarketplaces` in that file with `claude plugin marketplace add`;
- installs each plugin that file enables (currently pstack from `cursor/plugins`) with `claude plugin install`.

`./install.sh --check` reports what is linked and exits non-zero if anything is missing or stale.

Requirements: `bash`, `git`, `jq`, `python3` (for the context-checkpoint hook).

## Skills and plugins

Third-party skills come straight from their source as Claude Code plugins, not as copies in this repo. To add one, install it (`claude plugin install <name> --marketplace <owner/repo>`), then copy the `enabledPlugins` and `extraKnownMarketplaces` entries it adds to `~/.claude/settings.json` into `claude/settings.shared.json`.

Plugins synced from your claude.ai account (`@synced`) follow your login and can only be removed on claude.ai; `"<id>": false` under `enabledPlugins` turns one off on every machine meanwhile.

`agents/skills/` keeps the few skills that aren't plugins (`humanizer`, `find-skills`) for Codex and other agents that read `~/.agents/skills`.

## What is linked

| Repo path | Live location |
| --- | --- |
| `claude/CLAUDE.md`, `statusline-command.sh`, `agents/`, `bin/`, `skills/`, `commands/`, `hooks/` | `~/.claude/` |
| `codex/AGENTS.md`, `rules/`, `prompts/` | `~/.codex/` |
| `agents/skills/`, `agents/.skill-lock.json` | `~/.agents/` (shared skills, managed by `npx skills`) |

Everything else stays local: credentials, sessions, history, caches, plugins, databases, and machine-specific config (`~/.claude/settings.json`, `~/.codex/config.toml`). Settings every machine should share go in `claude/settings.shared.json` instead.

## Maintenance

New files inside a linked folder (a new agent, skill, command, hook or prompt) land here automatically. To track a new top-level item, move it into the repo, add it to `LINKS` in `install.sh`, and re-run the script.

If a tool rewrites a linked file (such as `CLAUDE.md`) by replacing it, the link becomes a plain file and edits stop showing in `git status`. `./install.sh --check` flags it as `local`; copy the file back into the repo and re-run `./install.sh`.

Codex appends commands you approve with "always allow" to `codex/rules/default.rules`. Prune project-specific ones before committing.
