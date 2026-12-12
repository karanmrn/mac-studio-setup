#!/usr/bin/env bash
# Install reviewed portable source without copying machine state or enabling hooks.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=config/portable-versions.sh
. "$ROOT/config/portable-versions.sh"
DRY_RUN=${INSTALL_DRY_RUN:-0}
CONFIG_ONLY=0
UPGRADE=0
PIPELINE=0
REPLACE=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --config-only) CONFIG_ONLY=1 ;;
    --upgrade) UPGRADE=1 ;;
    --replace-config) REPLACE=1 ;;
    --with-pipeline) PIPELINE=1 ;;
    --help)
      echo 'Usage: install.sh [--dry-run] [--config-only] [--upgrade] [--replace-config] [--with-pipeline]'
      exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done
[ -n "${HOME:-}" ] && [ "$HOME" != / ] && [[ "$HOME" = /* ]] || {
  echo 'HOME must be an absolute user home.' >&2; exit 1;
}
FM_HOME=${FM_HOME:-$HOME/karan-agent-workspace}
[[ "$FM_HOME" = /* ]] && [ "$FM_HOME" != / ] || {
  echo 'FM_HOME must be an absolute workspace path.' >&2; exit 1;
}
APPDIR=${MAC_SETUP_APPDIR:-/Applications}
T3_HOME=${T3CODE_HOME:-$HOME/.t3}
BACKUP_ROOT="$HOME/.local/state/mac-studio-setup/backups"
BACKUP_DIR="$BACKUP_ROOT/$(date -u +%Y%m%dT%H%M%SZ)-$$"
TMP=
REX_DOMAIN=com.superlogical.rex
# Remote Control lets clients drive the Rex app. configure_rex turns it on only while it applies
# the look. This holds the value to restore: absent, true, or false. Empty means nothing to restore.
REX_REMOTE_PREVIOUS=
say() { printf '%s\n' "$*"; }
restore_rex_remote_control() {
  case "$REX_REMOTE_PREVIOUS" in
    '') return 0 ;;
    absent) defaults delete "$REX_DOMAIN" rex.client.remoteControl >/dev/null 2>&1 || true ;;
    *) defaults write "$REX_DOMAIN" rex.client.remoteControl -bool "$REX_REMOTE_PREVIOUS" ;;
  esac
  REX_REMOTE_PREVIOUS=
  say 'Restored Rex Remote Control.'
}
cleanup() {
  restore_rex_remote_control
  [ -z "$TMP" ] || rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
run() {
  if [ "$DRY_RUN" = 1 ]; then printf 'DRY_RUN:'; printf ' %q' "$@"; printf '\n';
  else "$@"; fi
}
# Back up symlink nodes without following their targets. Refuse linked parents.
safe_parent() {
  local p
  p=$(dirname "$1")
  while [ "$p" != / ]; do
    [ ! -L "$p" ] || { say "Refusing linked parent: $p" >&2; exit 1; }
    p=$(dirname "$p")
  done
}
backup() {
  local dest=$1 saved
  saved="$BACKUP_DIR${dest}"
  safe_parent "$saved"
  run mkdir -p "$(dirname "$saved")"
  run cp -RPp "$dest" "$saved"
  say "Backup: $saved"
}
put() {
  local src=$1 dest=$2
  safe_parent "$dest"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    if [ ! -L "$dest" ] && cmp -s "$src" "$dest"; then say "Unchanged: $dest"; return; fi
    if [ "$REPLACE" != 1 ]; then
      say "Preserved existing config: $dest"
      say 'Review the template, then use --replace-config for a backed-up replacement.'
      return
    fi
    [ ! -d "$dest" ] || [ -L "$dest" ] || { say "Refusing directory: $dest" >&2; exit 1; }
    backup "$dest"
    run rm -f "$dest"
  fi
  run mkdir -p "$(dirname "$dest")"
  run cp "$src" "$dest"
}
fetch_binary() {
  local name=$1 version=$2 url=$3 digest=$4 archive=${5:-0} actual dest
  dest="$HOME/.local/bin/$name"
  safe_parent "$dest"
  if [ "$DRY_RUN" = 1 ]; then
    say "DRY_RUN: $name $version from $url (SHA-256 $digest)"
    return
  fi
  if [ -f "$dest" ] && [ ! -L "$dest" ] && grep -Eq "(^|[ v])${version//./\\.}($|[ ])" < <("$dest" --version 2>/dev/null); then
    say "Unchanged: $name $version"; return
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    [ "$UPGRADE" = 1 ] || { say "Preserved existing binary: $dest (use --upgrade)"; return; }
  fi
  [ -n "$TMP" ] || TMP=$(mktemp -d)
  curl --proto '=https' --tlsv1.2 -fsSL --max-filesize 100000000 "$url" -o "$TMP/asset"
  actual=$(shasum -a 256 "$TMP/asset" | awk '{print $1}')
  [ "$actual" = "$digest" ] || { say "Checksum mismatch: $name" >&2; exit 1; }
  if [ "$archive" = 1 ]; then
    mkdir -p "$TMP/unpack-$name"
    # Extract only the expected member, never arbitrary archive paths.
    tar -xzf "$TMP/asset" -C "$TMP/unpack-$name" "$name"
    [ -f "$TMP/unpack-$name/$name" ] && [ ! -L "$TMP/unpack-$name/$name" ] || exit 1
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then backup "$dest"; rm -f "$dest"; fi
  mkdir -p "$(dirname "$dest")"
  if [ "$archive" = 1 ]; then install -m 755 "$TMP/unpack-$name/$name" "$dest";
  else install -m 755 "$TMP/asset" "$dest"; fi
  "$dest" --version
}
# Install an app cask only when no copy of the app exists. Rex and T3 Code update themselves.
install_app_cask() {
  local cask=$1 app
  shift
  if [ "$DRY_RUN" != 1 ] && brew list --cask --versions "$cask" >/dev/null 2>&1; then
    say "Unchanged: $cask"; return
  fi
  for app in "$@"; do
    if [ -e "$APPDIR/$app" ]; then say "Preserved existing app: $APPDIR/$app"; return; fi
  done
  run env HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask "$cask"
}
# Install the pinned standalone t3 CLI once. Later versions come from `t3 update`.
install_t3_cli() {
  local launcher="$HOME/.local/bin/t3" target="$T3_HOME/runtime/versions/$T3_VERSION"
  local prefix="t3-$T3_VERSION-darwin-arm64" actual unpack
  safe_parent "$launcher"
  safe_parent "$target/t3"
  if [ -e "$launcher" ] || [ -L "$launcher" ]; then
    say "Preserved existing t3 command: $launcher (t3 update keeps it current)"; return
  fi
  if [ "$DRY_RUN" = 1 ]; then
    say "DRY_RUN: t3 $T3_VERSION from $T3_URL (SHA-256 $T3_SHA256), then t3 install"
    return
  fi
  if [ ! -f "$target/.install-complete" ] || [ "$(cat "$target/.install-complete")" != "$T3_VERSION" ]; then
    [ ! -e "$target" ] && [ ! -L "$target" ] || { say "Refusing incomplete T3 runtime: $target" >&2; exit 1; }
    [ -n "$TMP" ] || TMP=$(mktemp -d)
    curl --proto '=https' --tlsv1.2 -fsSL --max-filesize 400000000 "$T3_URL" -o "$TMP/t3.tar.gz"
    actual=$(shasum -a 256 "$TMP/t3.tar.gz" | awk '{print $1}')
    [ "$actual" = "$T3_SHA256" ] || { say 'Checksum mismatch: t3' >&2; exit 1; }
    # Accept only regular files and directories inside the expected release folder.
    tar -tvzf "$TMP/t3.tar.gz" | awk '{ t = substr($1, 1, 1); if (t != "-" && t != "d") bad = 1 } END { exit bad }' || {
      say 'Refusing t3 archive with links or special files.' >&2; exit 1;
    }
    tar -tzf "$TMP/t3.tar.gz" | awk -v p="$prefix/" 'index($0, p) != 1 && $0 != substr(p, 1, length(p) - 1) { bad = 1 } /(^|\/)\.\.(\/|$)/ { bad = 1 } END { exit bad }' || {
      say 'Refusing t3 archive with unexpected paths.' >&2; exit 1;
    }
    unpack="$TMP/unpack-t3"
    mkdir -p "$unpack"
    tar -xzf "$TMP/t3.tar.gz" -C "$unpack" "$prefix"
    [ -f "$unpack/$prefix/t3" ] && [ ! -L "$unpack/$prefix/t3" ] || { say 'The t3 archive has no t3 binary.' >&2; exit 1; }
    printf '%s\n' "$T3_VERSION" > "$unpack/$prefix/.install-complete"
    mkdir -p "$(dirname "$target")"
    mv "$unpack/$prefix" "$target"
  fi
  # The standalone t3 writes its own launcher, which `t3 update` later replaces.
  "$target/t3" install </dev/null
  "$launcher" --version
}
# The rex CLI is the Rex Server helper inside the app. Homebrew links it as `rex`.
rex_cli() {
  local app
  if command -v rex >/dev/null 2>&1; then command -v rex; return; fi
  for app in Rex.app 'Rex Beta.app'; do
    if [ -x "$APPDIR/$app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex" ]; then
      printf '%s\n' "$APPDIR/$app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"; return
    fi
  done
  return 1
}
# Apply the Herdr look to Rex through the open Rex app, the way its Settings window does.
# This never starts a Rex server. A marker records the applied look, so a rerun keeps later
# changes made in Rex Settings until --replace-config asks for the reviewed look again.
configure_rex() {
  local rex client look marker want action args home_from='"~/' home_to="\"$HOME/"
  rex=$(rex_cli) || { say 'Rex is not installed. Skipped the Rex look.'; return; }
  if ! "$rex" --autostart=false server status >/dev/null 2>&1; then
    say 'The Rex server is not running. Open Rex, then run install.sh --config-only for the Rex look.'
    return
  fi
  # Make the running server read the keys in ~/.config/rex/init.lua.
  run "$rex" --autostart=false config reload
  look="$ROOT/config/rex/look.txt"
  marker="$HOME/.local/state/mac-studio-setup/rex-look.sha256"
  safe_parent "$marker"
  want=$(cat "$look" "$ROOT/config/rex/catppuccin-mocha" | shasum -a 256 | awk '{print $1}')
  if [ -f "$marker" ] && [ "$(cat "$marker")" = "$want" ]; then say 'Unchanged: Rex look'; return; fi
  if [ -f "$marker" ] && [ "$REPLACE" != 1 ]; then
    say 'Preserved the current Rex look. Review config/rex, then use --replace-config to apply it.'
    return
  fi
  command -v jq >/dev/null || { say 'Install jq to apply the Rex look.'; return; }
  client=$("$rex" --autostart=false client ls --json | jq -r '[.clients[]
    | select(.info.kind == "app" and .connection_state == "connected")] | last | .client_id // empty')
  [ -n "$client" ] || { say 'No Rex window is open. Open Rex, then run install.sh --config-only.'; return; }
  safe_parent "$BACKUP_DIR/rex-preferences.plist"
  run mkdir -p "$BACKUP_DIR"
  run defaults export "$REX_DOMAIN" "$BACKUP_DIR/rex-preferences.plist"
  say "Backup: $BACKUP_DIR/rex-preferences.plist"
  allow_rex_remote_control "$rex" "$client" || return 0
  while read -r action args; do
    case "$action" in ''|'#'*) continue ;; esac
    # A JSON value that starts with ~/ names a path under this home.
    args=${args//$home_from/$home_to}
    if [ "$DRY_RUN" = 1 ]; then run "$rex" --autostart=false -C "$client" 'do' "$action" --args "$args"; continue; fi
    if ! "$rex" --autostart=false -C "$client" 'do' "$action" --args "$args" >/dev/null; then
      say "Rex refused $action. Read docs/REX-T3.md#apply-the-herdr-look, then rerun install.sh --config-only."
      restore_rex_remote_control
      return 0
    fi
    say "Rex: $action"
  done < "$look"
  restore_rex_remote_control
  [ "$DRY_RUN" != 1 ] || return 0
  mkdir -p "$(dirname "$marker")"
  printf '%s\n' "$want" > "$marker"
  say 'Applied the Rex look.'
}
# Turn on Remote Control for this run only and wait until the app accepts actions.
# The EXIT trap puts the previous value back, also when the installer fails.
allow_rex_remote_control() {
  local rex=$1 client=$2 previous try
  previous=$(defaults read "$REX_DOMAIN" rex.client.remoteControl 2>/dev/null || printf absent)
  case "$previous" in 1) return 0 ;; absent) ;; *) previous=false ;; esac
  if [ "$DRY_RUN" = 1 ]; then
    run defaults write "$REX_DOMAIN" rex.client.remoteControl -bool true
    say 'DRY_RUN: restore Rex Remote Control after the look is applied'
    return 0
  fi
  REX_REMOTE_PREVIOUS=$previous
  defaults write "$REX_DOMAIN" rex.client.remoteControl -bool true
  say 'Turned on Rex Remote Control for this run.'
  # client.update.status only reports the updater state. It changes nothing.
  for try in 1 2 3 4 5; do
    if "$rex" --autostart=false -C "$client" 'do' client.update.status >/dev/null 2>&1; then return 0; fi
    [ "$try" = 5 ] || sleep 1
  done
  say 'Rex did not accept actions. Read docs/REX-T3.md#apply-the-herdr-look.'
  restore_rex_remote_control
  return 1
}
# Shared agent guides (SOUL.md, VOICE.md, USER.md) live in the private repo karanmrn/prompt-mastery.
# global-AGENTS.md tells every agent to read them from ~/.config/agents/.
install_agent_guides() {
  local dir=${PROMPT_MASTERY_DIR:-$HOME/.prompt-mastery} guide dest
  if [ "$DRY_RUN" = 1 ]; then
    say "DRY_RUN: clone or update $dir, then link SOUL.md, VOICE.md and USER.md into $HOME/.config/agents"
    return 0
  fi
  if [ -d "$dir/.git" ]; then
    run git -C "$dir" pull --ff-only --quiet || say "Could not update $dir; left as is."
  elif command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    run gh repo clone karanmrn/prompt-mastery "$dir" -- --quiet
  else
    say 'Skipped agent guides: run gh auth login, then re-run install.sh.'
    return 0
  fi
  for guide in SOUL VOICE USER; do
    dest="$HOME/.config/agents/$guide.md"
    safe_parent "$dest"
    if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$dir/$guide.md" ]; then continue; fi
    if [ -e "$dest" ] && [ ! -L "$dest" ]; then backup "$dest"; fi
    run mkdir -p "$(dirname "$dest")"
    run ln -sfn "$dir/$guide.md" "$dest"
    say "Linked: $dest"
  done
}
checkout_firstmate() {
  local remote=https://github.com/karanmrn/firstmate.git head
  safe_parent "$FM_HOME/.git"
  if [ "$DRY_RUN" = 1 ]; then say "DRY_RUN: clone $remote at $FIRSTMATE_COMMIT to $FM_HOME"; return; fi
  if [ -e "$FM_HOME" ] || [ -L "$FM_HOME" ]; then
    [ -d "$FM_HOME/.git" ] && [ ! -L "$FM_HOME" ] || {
      say "Refusing non-clone Firstmate path: $FM_HOME" >&2; exit 1;
    }
    [ "$(git -C "$FM_HOME" remote get-url origin)" = "$remote" ] || {
      say 'Firstmate origin differs from the reviewed source.' >&2; exit 1;
    }
    head=$(git -C "$FM_HOME" rev-parse HEAD)
    [ "$head" = "$FIRSTMATE_COMMIT" ] || {
      say 'Existing Firstmate revision differs. Preserve it and use its owned update procedure.' >&2; exit 1;
    }
    [ -z "$(git -C "$FM_HOME" status --porcelain --untracked-files=no)" ] || {
      say 'Firstmate has tracked edits. Preserve them before setup.' >&2; exit 1;
    }
    say "Unchanged: Firstmate $head"
  else
    mkdir -p "$(dirname "$FM_HOME")"
    git clone --no-checkout "$remote" "$FM_HOME"
    git -C "$FM_HOME" checkout -B main "$FIRSTMATE_COMMIT"
    [ "$(git -C "$FM_HOME" rev-parse HEAD)" = "$FIRSTMATE_COMMIT" ] || exit 1
  fi
}
say 'Portable Codex/Herdr setup: gpt-6.2-sol, high reasoning.'
say 'Orchestrator: Firstmate on Claude Code claude-opus-5-5. Codex workers by task difficulty.'
say 'Capacity: one supervisor, one worker, one build at a time.'
if [ "$CONFIG_ONLY" != 1 ]; then
  [ "$(uname -s)-$(uname -m)" = Darwin-arm64 ] || {
    say 'Package installation requires Apple Silicon macOS. Use --config-only for fixtures.' >&2; exit 1;
  }
  if [ "$DRY_RUN" != 1 ]; then
    command -v brew >/dev/null || { say 'Install Homebrew from brew.sh first.' >&2; exit 1; }
    command -v gh >/dev/null || { say 'Run brew install gh, then gh auth login and gh auth setup-git.' >&2; exit 1; }
    gh auth status >/dev/null 2>&1 || { say 'Run gh auth login and gh auth setup-git first.' >&2; exit 1; }
  fi
  # Homebrew verifies its signed metadata and package checksums. No broad upgrade.
  for package in node@22 jq ripgrep python@3.13 starship; do
    if [ "$DRY_RUN" != 1 ] && brew list --versions "$package" >/dev/null 2>&1; then continue; fi
    run env HOMEBREW_NO_AUTO_UPDATE=1 brew install "$package"
  done
  for cask in wezterm claude-code font-jetbrains-mono-nerd-font font-hack-nerd-font; do
    if [ "$DRY_RUN" != 1 ] && brew list --cask --versions "$cask" >/dev/null 2>&1; then continue; fi
    run env HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask "$cask"
  done
  # The Studio may still carry the older Rex Beta preview. docs/REX-T3.md covers the move to Rex.
  install_app_cask rex-app Rex.app 'Rex Beta.app'
  install_app_cask t3-code@nightly 'T3 Code (Nightly).app'
  if [ "$DRY_RUN" != 1 ]; then
    NODE_PREFIX=$(brew --prefix node@22)
    export PATH="$NODE_PREFIX/bin:$PATH"
  fi
  for package in "@openai/codex@$CODEX_VERSION" "gh-axi@$GH_AXI_VERSION" "tasks-axi@$TASKS_AXI_VERSION" "quota-axi@$QUOTA_AXI_VERSION" "chrome-devtools-axi@$CHROME_DEVTOOLS_AXI_VERSION"; do
    name=${package%@*}
    version=${package##*@}
    if [ "$DRY_RUN" != 1 ] && grep -Fq "$name@$version" < <(npm list --global --prefix "$HOME/.local" --depth=0 "$name" 2>/dev/null); then continue; fi
    if [ "$DRY_RUN" != 1 ] && [ "$UPGRADE" != 1 ] && npm list --global --prefix "$HOME/.local" --depth=0 "$name" >/dev/null 2>&1; then
      say "Preserved existing npm package: $name (use --upgrade)"; continue
    fi
    case "$name" in @openai/codex) cli=codex ;; *) cli=$name ;; esac
    dest="$HOME/.local/bin/$cli"
    module="$HOME/.local/lib/node_modules/$name"
    safe_parent "$dest"
    safe_parent "$module"
    if [ -e "$dest" ] || [ -L "$dest" ] || [ -e "$module" ]; then
      if [ "$UPGRADE" != 1 ]; then
        say "Preserved existing npm destination: $name (use --upgrade)"
        continue
      fi
      if [ -e "$module" ] || [ -L "$module" ]; then backup "$module"; fi
      if [ -e "$dest" ] || [ -L "$dest" ]; then backup "$dest"; run rm -f "$dest"; fi
    fi
    # npm verifies registry tarball integrity. Explicit prefix avoids global config edits.
    run npm install --global --prefix "$HOME/.local" --registry=https://registry.npmjs.org "$package"
  done
  fetch_binary herdr "$HERDR_VERSION" "$HERDR_URL" "$HERDR_SHA256"
  fetch_binary treehouse "$TREEHOUSE_VERSION" "$TREEHOUSE_URL" "$TREEHOUSE_SHA256" 1
  install_t3_cli
  if [ "$PIPELINE" = 1 ]; then
    fetch_binary no-mistakes "$NO_MISTAKES_VERSION" "$NO_MISTAKES_URL" "$NO_MISTAKES_SHA256" 1
  fi
  checkout_firstmate
fi
put "$ROOT/config/codex/config.toml" "$HOME/.codex/config.toml"
put "$ROOT/config/herdr/config.toml" "$HOME/.config/herdr/config.toml"
put "$ROOT/config/herdr/plugins-local/launch-model/herdr-plugin.toml" "$HOME/.config/herdr/plugins-local/launch-model/herdr-plugin.toml"
put "$ROOT/config/herdr/plugins-local/launch-model/launch_model.py" "$HOME/.config/herdr/plugins-local/launch-model/launch_model.py"
put "$ROOT/config/terminal/wezterm.lua" "$HOME/.config/wezterm/wezterm.lua"
put "$ROOT/config/terminal/starship.toml" "$HOME/.config/starship.toml"
put "$ROOT/config/terminal/fleet-env.zsh" "$HOME/.config/mac-studio-setup/fleet-env.zsh"
put "$ROOT/config/agents/global-AGENTS.md" "$HOME/.config/agents/AGENTS.md"
put "$ROOT/config/agents/global-AGENTS.md" "$HOME/.claude/CLAUDE.md"
install_agent_guides
put "$ROOT/config/claude/statusline.sh" "$HOME/.claude/statusline.sh"
put "$ROOT/config/claude/settings.json.example" "$HOME/.claude/settings.json.example"
put "$ROOT/config/herdr/plugins.example.json" "$HOME/.config/mac-studio-setup/herdr-plugins.example.json"
put "$ROOT/config/rex/init.lua" "$HOME/.config/rex/init.lua"
put "$ROOT/config/rex/catppuccin-mocha" "$HOME/.config/rex/themes/catppuccin-mocha"
configure_rex
# Seed the Studio orchestrator config into the Firstmate home. Existing home files always stay.
if [ "$CONFIG_ONLY" = 1 ] || [ "$DRY_RUN" = 1 ] || [ -d "$FM_HOME/.git" ]; then
  seed_args=()
  [ "$DRY_RUN" != 1 ] || seed_args=(--dry-run)
  FM_HOME="$FM_HOME" bash "$ROOT/scripts/seed-firstmate-home.sh" ${seed_args[@]+"${seed_args[@]}"}
fi
say 'Next: source ~/.config/mac-studio-setup/fleet-env.zsh, then run codex login and claude auth login.'
say 'Read docs/OPUS-ORCHESTRATOR.md to start Firstmate on Claude Opus 5.5 and sign in to each subscription.'
say 'Review Firstmate repository hooks interactively before supervision. No trust store was copied.'
say 'Read docs/HOW-WE-WORK.md for startup, project registration, delivery, and capacity rules.'
say 'Read docs/REX-T3.md to sign in to Rex and T3 Code and to set up the Rex server.'
