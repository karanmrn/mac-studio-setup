#!/usr/bin/env bash
# Install one ephemeral Linux runner using the existing pubmax-ci image.
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
script_dir=$(cd "$(dirname "$0")" && pwd -P)
runtime="$HOME/karan-agent-workspace/data/mac-runner-reinstall"
agent="$HOME/Library/LaunchAgents/com.pubmax.ci-runners-v2.plist"
label=com.pubmax.ci-runners-v2

available=$(df -Pk /System/Volumes/Data | awk 'NR == 2 {print $4}')
if ! [[ "$available" =~ ^[0-9]+$ ]] || (( available < 39062500 )); then
  echo 'Runner installation refused: less than 40 GB free or disk check failed' >&2
  exit 1
fi
if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1 || [ -e "$agent" ]; then
  echo "Runner service already exists: $label" >&2
  exit 1
fi
colima start pubmax-ci --runtime docker --vm-type vz --vz-rosetta \
  --cpus 4 --memory 8 --disk 30 --root-disk 8 --mount none --activate=false \
  --ssh-agent=false --ssh-config=false --port-forwarder none --dns 1.1.1.1 --dns 8.8.8.8
docker --host "unix://$HOME/.colima/pubmax-ci/docker.sock" image inspect pubmax-actions-runner:ubuntu24-x64 >/dev/null
install -d -m 700 "$runtime"
install -m 700 "$script_dir/runner-supervisor.sh" "$runtime/runner-supervisor.sh"
/usr/libexec/PlistBuddy -c 'Clear dict' "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c "Add :Label string $label" "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c 'Add :ProgramArguments array' "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c "Add :ProgramArguments:0 string $runtime/runner-supervisor.sh" "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c 'Add :RunAtLoad bool true' "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c 'Add :KeepAlive bool true' "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c "Add :StandardOutPath string $runtime/runner.log" "$runtime/runner.plist"
/usr/libexec/PlistBuddy -c "Add :StandardErrorPath string $runtime/runner.log" "$runtime/runner.plist"
install -m 600 "$runtime/runner.plist" "$agent"
launchctl bootstrap "gui/$(id -u)" "$agent"
echo "Started $label. Check the runner in GitHub before enabling routing."
