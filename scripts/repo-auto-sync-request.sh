#!/usr/bin/env bash
# Every 2 days: ask firstmate to sync the captain's repos (captain request, 4 Dec 2026).
set -u
W=${FM_HOME:-$HOME/karan-agent-workspace}
export FM_HOME=$W PATH=/opt/homebrew/bin:/usr/bin:/bin:$PATH
mkdir -p "$W/data/repo-auto-sync"
"$W/bin/fm-inbox.sh" note "Scheduled repo sync (every 2 days, captain's standing request of 4 Dec 2026): dispatch sync workers, Codex Luna or Terra, for (1) karanmrn/firstmate fork: merge new kunchenguid/firstmate upstream commits via a PR on the fork, as fm-fork-sync-1201; (2) karanmrn/kstack: refresh from skills installed on this Mac, as kstack-sync-1201; (3) karanmrn/karan-herdr-shortcut-setup: match the Mac as it runs today, as dotfiles-sync-1201; (4) karanmrn/mac-studio-setup: match the live setup scripts, as mac-studio-setup-sync-1201. Skip a repo with nothing new. Merge green sync PRs." >> "$W/data/repo-auto-sync/request.log" 2>&1 || exit $?
echo "$(date -u +%FT%TZ) requested" >> "$W/data/repo-auto-sync/request.log"
