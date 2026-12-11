#!/usr/bin/env bash
# Read-only portable verification. Never starts Herdr, hooks, or a daemon.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ "${1:-}" = --studio ]; then shift; exec bash "$ROOT/scripts/verify-studio.sh" "$@"; fi
CONFIG_ONLY=0
if [ "${1:-}" = --config-only ]; then CONFIG_ONLY=1; shift; fi
[ "$#" = 0 ] || { echo 'Usage: verify.sh [--config-only|--studio]' >&2; exit 2; }
FM_HOME=${FM_HOME:-$HOME/karan-agent-workspace}
APPDIR=${MAC_SETUP_APPDIR:-/Applications}
fail=0
# The rex CLI is the Rex Server helper inside the app. Homebrew links it as `rex`.
rex_cli() {
  local rex app
  rex=$(command -v rex || true)
  for app in Rex.app 'Rex Beta.app'; do
    [ -n "$rex" ] || [ ! -x "$APPDIR/$app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex" ] ||
      rex="$APPDIR/$app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  done
  [ -n "$rex" ] && printf '%s\n' "$rex"
}
rex_version() {
  local rex
  rex=$(rex_cli) && "$rex" version --autostart=false >/dev/null
}
# `rex config check` loads init.lua in the CLI only. It never contacts or starts a server.
rex_config_loads() {
  local rex
  rex=$(rex_cli) && "$rex" config check --autostart=false >/dev/null
}
json_ok() { jq -e "$1" "$2" >/dev/null 2>&1; }
# The merged Claude settings must run the installed status line script.
claude_statusline() {
  json_ok '.statusLine.command | test("statusline\\.sh")' "$HOME/.claude/settings.json"
}
# Herdr shows a pane's harness in the agent sidebar only through its integrations.
herdr_sidebar_integration() {
  local status
  status=$(herdr integration status 2>/dev/null) || return 1
  grep -q '^claude: current' <<<"$status" && grep -q '^codex: current' <<<"$status"
}
check() {
  if "$@"; then printf 'PASS: %s\n' "$*";
  else printf 'FAIL: %s\n' "$*"; fail=$((fail + 1)); fi
}
check cmp -s "$ROOT/config/codex/config.toml" "$HOME/.codex/config.toml"
check cmp -s "$ROOT/config/herdr/config.toml" "$HOME/.config/herdr/config.toml"
check cmp -s "$ROOT/config/terminal/wezterm.lua" "$HOME/.config/wezterm/wezterm.lua"
check cmp -s "$ROOT/config/terminal/starship.toml" "$HOME/.config/starship.toml"
check cmp -s "$ROOT/config/terminal/fleet-env.zsh" "$HOME/.config/mac-studio-setup/fleet-env.zsh"
check cmp -s "$ROOT/config/agents/global-AGENTS.md" "$HOME/.config/agents/AGENTS.md"
check cmp -s "$ROOT/config/agents/global-AGENTS.md" "$HOME/.claude/CLAUDE.md"
GUIDES_DIR=${PROMPT_MASTERY_DIR:-$HOME/.prompt-mastery}
if [ -d "$GUIDES_DIR/.git" ]; then
  for guide in SOUL VOICE USER; do
    check test "$(readlink "$HOME/.config/agents/$guide.md")" = "$GUIDES_DIR/$guide.md"
  done
else
  printf 'SKIP: agent guides (%s not cloned; run gh auth login and install.sh)\n' "$GUIDES_DIR"
fi
check cmp -s "$ROOT/config/claude/statusline.sh" "$HOME/.claude/statusline.sh"
check cmp -s "$ROOT/config/claude/settings.json.example" "$HOME/.claude/settings.json.example"
check cmp -s "$ROOT/config/herdr/plugins.example.json" "$HOME/.config/mac-studio-setup/herdr-plugins.example.json"
check cmp -s "$ROOT/config/rex/init.lua" "$HOME/.config/rex/init.lua"
check cmp -s "$ROOT/config/rex/catppuccin-mocha" "$HOME/.config/rex/themes/catppuccin-mocha"
# Orchestrator config is seeded once. The home may change it later, so check shape, not equality.
check json_ok '(.rules | type == "array") and has("default")' "$FM_HOME/config/crew-dispatch.json"
check grep -qx herdr "$FM_HOME/config/backend"
check grep -Eqx '[a-z0-9-]+' "$FM_HOME/config/crew-harness"
check test -s "$FM_HOME/config/brief-include.md"
check json_ok '.tools | type == "array"' "$FM_HOME/config/watched-tools.json"
check test -x "$FM_HOME/data/deck/quota.sh"
if [ "$CONFIG_ONLY" != 1 ]; then
  # Orchestrator prerequisites: Claude runs Firstmate, the others are worker harnesses and tools.
  for cmd in brew gh git node python3 jq rg claude codex grok gh-axi tasks-axi quota-axi chrome-devtools-axi herdr treehouse no-mistakes t3; do
    check command -v "$cmd"
  done
  check test -d "$FM_HOME/.git"
  # Local readback only. Authentication and runtime compatibility require operator checks.
  check codex --version
  check herdr --version
  check treehouse --version
  check t3 --version
  check test -d "$APPDIR/T3 Code (Nightly).app"
  check rex_version
  check rex_config_loads
  check claude_statusline
  check herdr_sidebar_integration
  printf '%s\n' 'LOGIN/RUNTIME: review codex login status, /model, hook trust, and Herdr client/server compatibility interactively.'
  printf '%s\n' 'ORCHESTRATOR: check each subscription with quota-axi --full. See docs/OPUS-ORCHESTRATOR.md.'
  printf '%s\n' 'REX/T3: check sign-in, the Rex server, and T3 remote access with docs/REX-T3.md.'
fi
printf 'Verification failures: %s\n' "$fail"
[ "$fail" = 0 ]
