#!/bin/bash
# Install the weekly Firstmate lab prune LaunchAgent. Safe to re-run.
# --dry-run prints the rendered plist and changes nothing.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
FM_HOME="${FM_HOME:-$HOME/karan-agent-workspace}"
label=com.firstmate.lab-prune
template="$ROOT/config/launchagents/$label.plist"
script_dest="$HOME/.local/share/mac-studio-setup/lab-prune.sh"
agent="$HOME/Library/LaunchAgents/$label.plist"

dry_run=0
case "${1:-}" in
  --dry-run) dry_run=1 ;;
  '') ;;
  *) echo "Usage: install-lab-prune.sh [--dry-run]" >&2; exit 2 ;;
esac

xml_escape() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
sed_escape() { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }

rendered=$(mktemp "${TMPDIR:-/tmp}/lab-prune-plist.XXXXXX")
trap 'rm -f "$rendered"' EXIT
sed -e "s|__HOME__|$(sed_escape "$(xml_escape "$HOME")")|g" \
    -e "s|__FM_HOME__|$(sed_escape "$(xml_escape "$FM_HOME")")|g" \
    "$template" > "$rendered"
plutil -lint "$rendered" >/dev/null

if [ "$dry_run" = 1 ]; then
  echo "Would install $ROOT/scripts/lab-prune.sh to $script_dest"
  echo "Would install $agent:"
  cat "$rendered"
  exit 0
fi

install -d "$(dirname "$script_dest")" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs/mac-studio-setup"
install -m 755 "$ROOT/scripts/lab-prune.sh" "$script_dest"
install -m 644 "$rendered" "$agent"
if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
  launchctl bootout "gui/$(id -u)/$label"
fi
launchctl bootstrap "gui/$(id -u)" "$agent"
echo "Loaded $label. It runs on Sundays at 05:00. Log: ~/Library/Logs/mac-studio-setup/lab-prune.log"
