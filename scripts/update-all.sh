#!/usr/bin/env bash
# Daily fleet update: brew, npm globals, self-updaters, skills, gstack, Claude plugins, firstmate.
# Rex and T3 Code desktop apps update themselves in-app. brew upgrade skips auto-updating casks.
# Stop shared work before running the updater (see docs/UPDATING.md).
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case "${1:-}" in
  --pinned)
    shift
    exec bash "$ROOT/install.sh" --upgrade "$@"
    ;;
  --studio)
    shift
    ;;
esac
case "${1:-}" in
  --dry-run)
    if [ "$#" -ne 1 ]; then
      echo "Usage: update-all.sh [--studio] [--dry-run] | --pinned [installer options]" >&2
      exit 2
    fi
    cat <<'EOF'
Dry run: no updates or log writes
brew update and upgrade
npm globals: install latest individually, except npm and prime-agent
self-updaters: grok, cursor-agent, no-mistakes, vp, treehouse, omp, devin, opencode, droid, hermes, t3, uv
t3: no input and no background service restart
Rex and T3 Code apps: in-app updates, not brew upgrade
skills: refresh Herdr skill and update global skills
gstack: compare versions and update when different
Claude plugins: update installed plugins
Firstmate: run fm-update.sh when present
Report installed versions
EOF
    exit 0
    ;;
  '') ;;
  *) echo "Usage: update-all.sh [--studio] [--dry-run] | --pinned [installer options]" >&2; exit 2 ;;
esac

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FM_HOME="${FM_HOME:-$HOME/karan-agent-workspace}"
LOG="${FM_DECK_DIR:-$FM_HOME/data/deck}/update-all.log"
mkdir -p "$(dirname "$LOG")"
exec >>"$LOG" 2>&1

export PATH="$HOME/.local/share/vite-plus/bin:$HOME/.local/bin:$HOME/.no-mistakes/bin:/opt/homebrew/bin:$HOME/.grok/bin:$PATH"

echo "===== update-all $(date -u '+%F %T')Z repo=$REPO_ROOT ====="

step() { echo "--- $1"; }

step brew
brew update >/dev/null 2>&1 || true
brew upgrade 2>&1 | grep -iE 'upgrad|already|error' | head -20 || true

step npm-globals
# Exclude the local prime-agent build and npm itself, as in the live updater.
npm_globals=$(npm ls -g --depth=0 --json 2>/dev/null | python3 -c 'import json,sys; print(" ".join(k for k in json.load(sys.stdin).get("dependencies",{}) if k not in ("prime-agent","npm")))')
# Install each package separately so one failure does not block the others.
for pkg in $npm_globals; do
  if ! npm install -g "$pkg@latest" >/dev/null 2>&1; then
    echo "npm update failed: $pkg"
  fi
done

step self-updaters
command -v grok >/dev/null 2>&1 && grok update 2>&1 | tail -1 || echo "skip grok"
command -v cursor-agent >/dev/null 2>&1 && cursor-agent update 2>&1 | tail -1 || echo "skip cursor-agent"
if command -v no-mistakes >/dev/null 2>&1; then
  if no-mistakes axi status 2>/dev/null | grep -q running; then
    echo "skip no-mistakes update (pipeline running)"
  else
    no-mistakes update 2>&1 | tail -1 || true
  fi
else
  echo "skip no-mistakes"
fi
command -v vp >/dev/null 2>&1 && vp upgrade 2>&1 | tail -1 || echo "skip vp"
command -v treehouse >/dev/null 2>&1 && treehouse update 2>&1 | tail -1 || echo "skip treehouse"

for updater in omp devin opencode droid hermes t3; do
  if command -v "$updater" >/dev/null 2>&1; then
    action=update
    [ "$updater" = opencode ] && action=upgrade
    if [ "$updater" = opencode ]; then
      CI=1 python3 "$ROOT/scripts/noninteractive-upgrade.py" "$updater" "$action" 2>&1 || echo "$updater $action failed or was cancelled"
    elif [ "$updater" = t3 ]; then
      # Without --yes, t3 never restarts its background service under running agent turns.
      python3 "$ROOT/scripts/noninteractive-upgrade.py" t3 update 2>&1 || echo "t3 update failed or was cancelled"
    elif [ "$updater" = devin ]; then
      "$updater" "$action" </dev/null 2>&1 || echo "devin update failed; check Devin authentication"
    else
      "$updater" "$action" 2>&1 || echo "$updater $action failed"
    fi
  else
    echo "skip $updater"
  fi
done
if command -v uv >/dev/null 2>&1; then
  uv tool upgrade --all 2>&1 || echo "uv tool upgrade failed"
else
  echo "skip uv"
fi

step skills
if command -v herdr >/dev/null 2>&1; then
  skill_dir="$HOME/.agents/skills/herdr"
  mkdir -p "$skill_dir"
  skill_tmp="$(mktemp "$skill_dir/.SKILL.md.XXXXXX")"
  if herdr --skill > "$skill_tmp" && [ -s "$skill_tmp" ]; then
    mv "$skill_tmp" "$skill_dir/SKILL.md"
  else
    rm -f "$skill_tmp"
    echo "herdr skill refresh failed"
  fi
else
  echo "skip herdr skill refresh"
fi
npx -y skills@latest update -g -y 2>&1 | grep -E 'Updated|up to date|failed|error' | tail -8 || true

step gstack
GSTACK_DIR="$HOME/.agents/skills/gstack"
local_v=""
up_v=""
if [ -f "$GSTACK_DIR/VERSION" ]; then
  local_v="$(cat "$GSTACK_DIR/VERSION")"
fi
if command -v gh >/dev/null 2>&1; then
  up_v="$(gh api repos/garrytan/gstack/contents/VERSION --jq .content 2>/dev/null | base64 -d 2>/dev/null | tr -d '\n' | head -1)"
fi
echo "gstack local=${local_v:-missing} upstream=${up_v:-unknown}"
if [ -n "$up_v" ] && [ -n "$local_v" ] && [ "$local_v" != "$up_v" ]; then
  tmp="$(mktemp -d)"
  if git clone -q --single-branch --depth 1 https://github.com/garrytan/gstack.git "$tmp/gstack"; then
    mv "$GSTACK_DIR" "$HOME/.agents/skills/gstack.prev-$local_v" 2>/dev/null || true
    mv "$tmp/gstack" "$GSTACK_DIR"
    if [ -x "$GSTACK_DIR/setup" ]; then
      (cd "$GSTACK_DIR" && ./setup >/dev/null 2>&1) || echo "gstack setup warned"
    fi
    echo "gstack upgraded to $up_v"
  fi
  rm -rf "$tmp"
fi

step claude-plugins
if command -v claude >/dev/null 2>&1; then
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    claude plugin update "$p" 2>&1 | tail -1 | cut -c1-120 || true
  done < <(claude plugin list 2>/dev/null | grep -oE '❯ [^ ]+' | sed 's/❯ //' || true)
else
  echo "skip claude plugins"
fi

step firstmate
if [ -x "$FM_HOME/bin/fm-update.sh" ]; then
  (cd "$FM_HOME" && bin/fm-update.sh 2>&1 | head -3) || true
else
  echo "skip fm-update (no clone)"
fi

step versions
for c in brew gh claude codex opencode pi grok cursor-agent herdr no-mistakes treehouse quota-axi t3; do
  if command -v "$c" >/dev/null 2>&1; then
    ver="$("$c" --version 2>&1 | head -1 | grep -oE '[0-9]+(\.[0-9]+){1,2}' | head -1)"
    printf '%s=%s ' "$c" "${ver:-ok}"
  fi
done
# rex has no --version flag. Read the version without starting a server.
if command -v rex >/dev/null 2>&1; then
  ver="$(rex version --autostart=false 2>&1 | head -1 | grep -oE '[0-9]+(\.[0-9]+){1,2}' | head -1)"
  printf 'rex=%s ' "${ver:-ok}"
fi
echo

echo "===== done $(date -u '+%F %T')Z ====="
