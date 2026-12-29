#!/usr/bin/env bash
# Daily fleet update: brew, npm globals, self-updaters, skills, kstack sync, gstack, Claude plugins,
# firstmate.
# Rex and T3 Code desktop apps update themselves in-app. brew upgrade skips auto-updating casks.
# Stop shared work before running the updater (see docs/UPDATING.md).
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FM_HOME="${FM_HOME:-$HOME/karan-agent-workspace}"
KSTACK_DIR="${KSTACK_DIR:-$FM_HOME/projects/kstack}"
KSTACK_REPO="${KSTACK_REPO:-https://github.com/karanmrn/kstack.git}"
UPDATER="$ROOT/scripts/noninteractive-upgrade.py"

# Run the kstack daily sync from the checkout. Pass --dry-run to report only.
# The sync writes the per-author summary lines. Per-skill override lines are left out.
kstack_sync() {
  python3 "$UPDATER" --name "kstack sync" --timeout "${UPDATE_ALL_LONG_TIMEOUT:-900}" \
    -- python3 "$KSTACK_DIR/scripts/kstack.py" sync "$@" 2>&1 | grep -vE '^  [+-] ' || true
}

# Clone the kstack checkout, or fast-forward it to its default branch.
# Never change a checkout with local changes or on another branch.
kstack_checkout() {
  if [ ! -e "$KSTACK_DIR" ]; then
    mkdir -p "$(dirname "$KSTACK_DIR")"
    git clone -q "$KSTACK_REPO" "$KSTACK_DIR" >/dev/null 2>&1 || { echo "clone of $KSTACK_REPO failed"; return 1; }
    return 0
  fi
  [ -d "$KSTACK_DIR/.git" ] || { echo "$KSTACK_DIR is not a git checkout"; return 1; }
  [ -z "$(git -C "$KSTACK_DIR" status --porcelain 2>/dev/null)" ] || { echo "checkout has local changes; left untouched"; return 1; }
  local default branch
  default="$(git -C "$KSTACK_DIR" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"
  default="${default#origin/}"
  branch="$(git -C "$KSTACK_DIR" symbolic-ref --quiet --short HEAD 2>/dev/null)"
  if [ -n "$default" ] && [ "$branch" != "$default" ]; then
    echo "checkout is on ${branch:-a detached HEAD}, not $default; left untouched"
    return 1
  fi
  git -C "$KSTACK_DIR" fetch -q origin >/dev/null 2>&1 || { echo "fetch failed"; return 1; }
  git -C "$KSTACK_DIR" merge -q --ff-only "@{upstream}" >/dev/null 2>&1 || { echo "fast-forward failed"; return 1; }
}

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
self-updaters: no input, a time limit per tool, and one sign-in line for grok and cursor-agent
devin: pseudo-terminal that only receives end of file
opencode: update through its owning installer, not the opencode upgrade prompt
t3: no input and no background service restart
Rex and T3 Code apps: in-app updates, not brew upgrade
skills: refresh Herdr skill and update global skills
kstack: fast-forward the kstack checkout, then run kstack sync (report below)
gstack: compare versions and update when different
Claude plugins: update installed plugins
Firstmate: run fm-update.sh when present
Report installed versions
EOF
    # Report what the kstack sync would change. Fetch, commit, push and install nothing.
    echo "--- kstack sync --dry-run ($KSTACK_DIR, not fetched)"
    if [ -f "$KSTACK_DIR/scripts/kstack.py" ]; then
      kstack_sync --dry-run </dev/null
    else
      echo "kstack sync: no checkout; a real run clones $KSTACK_REPO"
    fi
    exit 0
    ;;
  '') ;;
  *) echo "Usage: update-all.sh [--studio] [--dry-run] | --pinned [installer options]" >&2; exit 2 ;;
esac

REPO_ROOT="$ROOT"
LOG="${FM_DECK_DIR:-$FM_HOME/data/deck}/update-all.log"
mkdir -p "$(dirname "$LOG")"
exec >>"$LOG" 2>&1
# No step may wait on a prompt, so every command reads from /dev/null.
exec </dev/null

# Match the login shell order. Vite+ holds stale copies of grok and opencode,
# so it must come after the installs the shell uses.
# Tests set HOMEBREW_PREFIX to an empty directory so that no host tool runs.
export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.grok/bin:$HOME/.no-mistakes/bin:${HOMEBREW_PREFIX:-/opt/homebrew}/bin:$HOME/.local/share/vite-plus/bin:$PATH"

# npm 12 blocks install scripts unless a package is named here. Grok and zvec-grep
# unpack their binary in one, so a blocked script leaves the old version running.
# "grok update" also installs through npm, so set this for every step.
export npm_config_allow_scripts="@xai-official/grok,@zvec/zvec-grep"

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
# Each updater runs with no input and a time limit, so a prompt cannot stop the run.
updater() {
  python3 "$UPDATER" "$@" 2>&1 || true
}
if command -v grok >/dev/null 2>&1; then
  updater --name grok --tail 1 --login-hint "grok login" -- grok update
else
  echo "skip grok"
fi
if command -v cursor-agent >/dev/null 2>&1; then
  updater --name cursor-agent --tail 1 --login-hint "cursor-agent login" -- cursor-agent update
else
  echo "skip cursor-agent"
fi
if command -v no-mistakes >/dev/null 2>&1; then
  if no-mistakes axi status </dev/null 2>/dev/null | grep -q running; then
    echo "skip no-mistakes update (pipeline running)"
  else
    updater --name no-mistakes --tail 1 -- no-mistakes update
  fi
else
  echo "skip no-mistakes"
fi
if command -v vp >/dev/null 2>&1; then
  updater --name vp --tail 1 -- vp upgrade
else
  echo "skip vp"
fi
if command -v treehouse >/dev/null 2>&1; then
  updater --name treehouse --tail 1 -- treehouse update
else
  echo "skip treehouse"
fi
for tool in omp devin opencode droid hermes t3; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "skip $tool"
    continue
  fi
  case "$tool" in
    devin)
      # devin update exits without output when it has no terminal.
      updater --name devin --pty -- devin update
      ;;
    opencode)
      # Update opencode through the installer that owns it. A plain
      # opencode upgrade asks "Install anyways?" for a managed copy.
      case "$(command -v opencode)" in
        "$HOME/.opencode/bin/"*) updater --name opencode -- opencode upgrade --method curl ;;
        */vite-plus/*) updater --name opencode -- vp update -g opencode-ai ;;
        */homebrew/*) echo "skip opencode (brew upgrade owns it)" ;;
        *) updater --name opencode -- opencode upgrade ;;
      esac
      ;;
    hermes) updater --name hermes --timeout "${UPDATE_ALL_LONG_TIMEOUT:-900}" -- hermes update ;;
    # Without --yes, t3 never restarts its background service under running agent turns.
    *) updater --name "$tool" -- "$tool" update ;;
  esac
done
if command -v uv >/dev/null 2>&1; then
  updater --name uv --timeout "${UPDATE_ALL_LONG_TIMEOUT:-900}" -- uv tool upgrade --all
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

step kstack
# A kstack failure prints one line and the update continues.
if ! command -v git >/dev/null 2>&1; then
  echo "kstack sync failed: git not found"
elif reason="$(GIT_TERMINAL_PROMPT=0 kstack_checkout)"; then
  kstack_sync
  if [ -f "$HOME/.config/kstack/daily-evaluations" ]; then
    updater --name "kstack evaluations" --timeout 3600 -- python3 -I "$ROOT/scripts/kstack-daily.py" "$KSTACK_DIR"
  fi
else
  echo "kstack sync failed: $reason"
fi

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
