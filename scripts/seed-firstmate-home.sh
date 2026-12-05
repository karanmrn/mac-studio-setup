#!/usr/bin/env bash
# Seed a Firstmate home with the Studio orchestrator config. Never overwrite a home's file.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TEMPLATE="$ROOT/config/firstmate-home"
DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --help) echo 'Usage: seed-firstmate-home.sh [--dry-run]  (FM_HOME selects the home)'; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done
FM_HOME=${FM_HOME:-$HOME/karan-agent-workspace}
[[ "$FM_HOME" = /* ]] && [ "$FM_HOME" != / ] || { echo 'FM_HOME must be an absolute workspace path.' >&2; exit 1; }
say() { printf '%s\n' "$*"; }
# Refuse linked parents rather than writing into another config owner.
safe_parent() {
  local p
  p=$(dirname "$1")
  while [ "$p" != / ]; do
    [ ! -L "$p" ] || { say "Refusing linked parent: $p" >&2; exit 1; }
    p=$(dirname "$p")
  done
}
# Copy one file only when the home has no file at that path.
seed() {
  local src=$1 dest=$2 mode=$3
  safe_parent "$dest"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    if [ ! -L "$dest" ] && cmp -s "$src" "$dest"; then say "Unchanged: $dest"
    else say "Preserved existing Firstmate config: $dest"; fi
    return
  fi
  if [ "$DRY_RUN" = 1 ]; then say "DRY_RUN: seed $dest"; return; fi
  mkdir -p "$(dirname "$dest")"
  install -m "$mode" "$src" "$dest"
  say "Seeded: $dest"
}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
# watched-tools.json names the home's own checkout. Escape the path for a JSON string.
home_json=${FM_HOME//\\/\\\\}
home_json=${home_json//\"/\\\"}
template=$(cat "$TEMPLATE/watched-tools.json")
printf '%s\n' "${template//__FM_HOME__/$home_json}" > "$TMP/watched-tools.json"
for name in backend crew-harness crew-dispatch.json brief-include.md herdr-presentation-spaces; do
  seed "$TEMPLATE/$name" "$FM_HOME/config/$name" 644
done
seed "$TMP/watched-tools.json" "$FM_HOME/config/watched-tools.json" 644
# The Claude status line reads quota.line, which this deck script writes.
seed "$ROOT/config/deck/quota.sh" "$FM_HOME/data/deck/quota.sh" 755
