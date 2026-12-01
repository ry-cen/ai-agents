#!/usr/bin/env bash
# Link this repo into ~/.claude, ~/.codex and ~/.agents, and merge the shared
# Claude settings into ~/.claude/settings.json. Safe to re-run.
#
#   ./install.sh            install (backs up anything it replaces)
#   ./install.sh --dry-run  show what would change
#   ./install.sh --check    report link status only; exits 1 if anything is off
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"
MODE=install
case "${1:-}" in
  "") ;;
  --dry-run|-n) MODE=dry ;;
  --check) MODE=check ;;
  -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "unknown option: $1" >&2; exit 2 ;;
esac

# repo path -> live path
LINKS=(
  "claude/CLAUDE.md:$HOME/.claude/CLAUDE.md"
  "claude/statusline-command.sh:$HOME/.claude/statusline-command.sh"
  "claude/agents:$HOME/.claude/agents"
  "claude/bin:$HOME/.claude/bin"
  "claude/skills:$HOME/.claude/skills"
  "claude/commands:$HOME/.claude/commands"
  "claude/hooks:$HOME/.claude/hooks"
  "codex/AGENTS.md:$HOME/.codex/AGENTS.md"
  "codex/rules:$HOME/.codex/rules"
  "codex/prompts:$HOME/.codex/prompts"
  "agents/skills:$HOME/.agents/skills"
  "agents/.skill-lock.json:$HOME/.agents/.skill-lock.json"
)

problems=0
say() { local m="$*"; printf '%s\n' "${m//$HOME/~}"; }
run() { if [ "$MODE" = dry ]; then say "  would: $*"; else "$@"; fi; }

# Move entries the repo gitignores (tool-managed state such as
# claude/skills/synced) from a backed-up folder into the repo copy, so
# installing doesn't strand them in the backup.
adopt_ignored() {
  local backup="$1" src="$2" entry name
  [ -d "$backup" ] || return 0
  for entry in "$backup"/* "$backup"/.[!.]*; do
    [ -e "$entry" ] || continue
    name="$(basename "$entry")"
    local rel="$src/$name"; [ -d "$entry" ] && rel="$rel/"
    if [ ! -e "$REPO/$src/$name" ] && git -C "$REPO" check-ignore -q "$rel"; then
      say "  kept $name (moved into $src/, gitignored)"
      mv "$entry" "$REPO/$src/$name"
    fi
  done
}

link_one() {
  local src="$1" dest="$2" target="$REPO/$1"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$target" ]; then
    [ "$MODE" = check ] && say "ok      $dest"
    return 0
  fi
  if [ "$MODE" = check ]; then
    if [ -L "$dest" ]; then say "wrong   $dest -> $(readlink "$dest")"
    elif [ -e "$dest" ]; then say "local   $dest (not linked)"
    else say "missing $dest"; fi
    problems=$((problems + 1))
    return 0
  fi
  say "link    $dest -> $target"
  [ -d "$(dirname "$dest")" ] || run mkdir -p "$(dirname "$dest")"
  if [ -L "$dest" ]; then
    run rm "$dest"
  elif [ -e "$dest" ]; then
    local backup="$dest.bak-$STAMP"
    say "  backing up existing to $backup"
    run mv "$dest" "$backup"
    [ "$MODE" = install ] && adopt_ignored "$backup" "$src"
  fi
  run ln -s "$target" "$dest"
}

# Shared keys win; hook entries are appended to the local ones (deduplicated),
# so per-machine hooks and every other local setting survive.
merge_settings() {
  local shared="$REPO/claude/settings.shared.json" dest="$HOME/.claude/settings.json"
  command -v jq >/dev/null || { say "skip    settings merge (jq not installed)"; problems=$((problems + 1)); return 0; }
  local current='{}'
  [ -f "$dest" ] && current="$(cat "$dest")"
  local merged
  merged="$(jq -n --argjson local "$current" --slurpfile shared "$shared" '
    ($shared[0]) as $s
    | ($local * ($s | del(.hooks)))
    | .hooks = reduce ($s.hooks // {} | keys[]) as $ev
        (($local.hooks // {}); .[$ev] = ((.[$ev] // []) + [$s.hooks[$ev][] | select(. as $h | ($local.hooks[$ev] // []) | index([$h]) | not)]))
  ')"
  if [ "$merged" = "$(printf '%s' "$current" | jq .)" ]; then
    [ "$MODE" = install ] || say "ok      $dest"
    return 0
  fi
  if [ "$MODE" = check ]; then
    say "stale   $dest (shared settings not merged)"; problems=$((problems + 1)); return 0
  fi
  say "merge   claude/settings.shared.json -> $dest"
  if [ "$MODE" = dry ]; then
    diff <(printf '%s' "$current" | jq .) <(printf '%s\n' "$merged") | sed 's/^/  /' || true
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  [ -f "$dest" ] && cp "$dest" "$dest.bak-$STAMP"
  printf '%s\n' "$merged" > "$dest"
}

# Register every marketplace the shared settings declare, so the plugins below
# can be found on a fresh machine.
install_marketplaces() {
  command -v claude >/dev/null || { say "skip    marketplaces (claude CLI not found)"; return 0; }
  local known name source
  known="$(claude plugin marketplace list --json 2>/dev/null | jq -r '.[].name' 2>/dev/null || true)"
  # Read from fd 3 so commands run in the loop can't swallow the list.
  while IFS=$'\t' read -r name source <&3; do
    if printf '%s\n' "$known" | grep -qxF "$name"; then
      [ "$MODE" = check ] && say "ok      marketplace $name"
      continue
    fi
    if [ -z "$source" ]; then
      say "skip    marketplace $name (unsupported source)"; continue
    fi
    if [ "$MODE" = check ]; then say "missing marketplace $name"; problems=$((problems + 1)); continue; fi
    say "add     marketplace $name ($source)"
    run claude plugin marketplace add "$source"
  done 3< <(jq -r '.extraKnownMarketplaces // {} | to_entries[]
    | [.key, (.value.source | if type != "object" then null
        elif .source == "github" then .repo
        elif .source == "git" or .source == "url" then .url
        elif .source == "directory" then .path else null end // "")] | @tsv' \
    "$REPO/claude/settings.shared.json")
}

# Install every plugin the shared settings enable (claude plugin install is a
# no-op when the plugin is already there).
install_plugins() {
  command -v claude >/dev/null || { say "skip    plugins (claude CLI not found)"; return 0; }
  local id installed
  installed="$(claude plugin list --json 2>/dev/null | jq -r '.[].id' 2>/dev/null || true)"
  for id in $(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$REPO/claude/settings.shared.json"); do
    if printf '%s\n' "$installed" | grep -qxF "$id"; then
      [ "$MODE" = check ] && say "ok      plugin $id"
      continue
    fi
    if [ "$MODE" = check ]; then say "missing plugin $id"; problems=$((problems + 1)); continue; fi
    say "plugin  $id"
    run claude plugin install "$id" -y
  done
}

for pair in "${LINKS[@]}"; do link_one "${pair%%:*}" "${pair#*:}"; done
merge_settings
install_marketplaces
install_plugins

if [ "$MODE" = check ]; then
  [ "$problems" -eq 0 ] && say "all good" || { say "$problems item(s) need ./install.sh"; exit 1; }
elif [ "$MODE" = install ]; then
  say "done. Backups (if any) are next to the originals as *.bak-$STAMP."
fi
