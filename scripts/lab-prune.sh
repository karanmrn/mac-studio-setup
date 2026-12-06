#!/bin/bash
# Prune finished Firstmate task lab folders under $FM_HOME/data.
#
# A task folder is finished when $FM_HOME/state/<task>.meta does not exist.
# For a finished folder that nothing touched for --days days, delete each
# subdirectory and keep the top-level files (reports, logs, briefs).
# Skip a subdirectory that holds a git repo with uncommitted tracked changes
# or with commits that are on no remote. Log every deletion and every skip.
#
# Runs under macOS /bin/bash 3.2 from launchd. Keep it free of bash 4 features.
set -u -o pipefail
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
# Never let git rewrite an index while it inspects a repo. A rewrite would
# change the folder mtime and push the folder past the next weekly run.
export GIT_OPTIONAL_LOCKS=0

usage() {
  cat <<'EOF'
Usage: lab-prune.sh [--dry-run] [--days N] [--fm-home PATH] [--log PATH]

Delete the subdirectories of finished Firstmate task folders in FM_HOME/data.

  --dry-run      Report what would be deleted. Delete nothing.
  --days N       Minimum age in days of the newest file in a folder (default 7).
  --fm-home PATH Firstmate home (default $FM_HOME or ~/karan-agent-workspace).
  --log PATH     Log file (default ~/Library/Logs/mac-studio-setup/lab-prune.log).

Folders named in LAB_PRUNE_KEEP (space-separated) or referenced by a plist in
LAB_PRUNE_LAUNCH_AGENTS (default ~/Library/LaunchAgents) are never touched.
EOF
}

dry_run=0
days=7
fm_home="${FM_HOME:-$HOME/karan-agent-workspace}"
log_file="$HOME/Library/Logs/mac-studio-setup/lab-prune.log"
launch_agents="${LAB_PRUNE_LAUNCH_AGENTS:-$HOME/Library/LaunchAgents}"
# Service folders under data/ that hold live scripts, archives, or backups.
keep_names="archive backups deck repo-auto-sync ${LAB_PRUNE_KEEP:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry_run=1 ;;
    --days) days="${2:-}"; shift ;;
    --fm-home) fm_home="${2:-}"; shift ;;
    --log) log_file="${2:-}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'lab-prune: unknown argument: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

case "$days" in
  ''|*[!0-9]*) printf 'lab-prune: --days needs a whole number\n' >&2; exit 2 ;;
esac
case "$fm_home" in
  /*) ;;
  *) printf 'lab-prune: --fm-home must be an absolute path\n' >&2; exit 2 ;;
esac
data_dir="${fm_home%/}/data"
state_dir="${fm_home%/}/state"
if [ ! -d "$data_dir" ] || [ -L "$data_dir" ] || [ ! -d "$state_dir" ]; then
  printf 'lab-prune: missing data or state directory under %s\n' "$fm_home" >&2
  exit 2
fi

mkdir -p "$(dirname "$log_file")" || exit 2
lock_dir="$log_file.lock"
if ! mkdir "$lock_dir" 2>/dev/null; then
  printf 'lab-prune: another run holds %s\n' "$lock_dir" >&2
  exit 1
fi
work_dir=$(mktemp -d "${TMPDIR:-/tmp}/lab-prune.XXXXXX") || { rmdir "$lock_dir"; exit 2; }
cleanup() { rm -rf "$work_dir"; rmdir "$lock_dir" 2>/dev/null; }
trap cleanup EXIT
trap 'exit 130' INT TERM

if [ "$dry_run" = 1 ]; then mode=dry-run; else mode=prune; fi

log() {
  # log ACTION SIZE_KB PATH [DETAIL]
  local line
  line=$(printf '%s %s %-14s %10s %s%s' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$mode" "$1" "$(human "$2")" "$3" "${4:+ ($4)}")
  printf '%s\n' "$line"
  printf '%s\n' "$line" >> "$log_file"
}

note() {
  local line
  line="$(date -u +%Y-%m-%dT%H:%M:%SZ) $mode $*"
  printf '%s\n' "$line"
  printf '%s\n' "$line" >> "$log_file"
}

human() {
  awk -v kb="${1:-0}" 'BEGIN {
    if (kb == "-") { print "-"; exit }
    split("KiB MiB GiB TiB", u, " "); v = kb; i = 1
    while (v >= 1024 && i < 4) { v /= 1024; i++ }
    printf (i == 1 ? "%d %s" : "%.1f %s"), v, u[i]
  }'
}

size_kb() {
  du -sk "$1" 2>/dev/null | awk '{print $1; found = 1} END {if (!found) print 0}'
}

# Folders that an installed LaunchAgent points into are live service folders.
referenced_by_launch_agent() {
  local name=$1
  [ -d "$launch_agents" ] || return 1
  grep -l -F -e "$data_dir/$name/" -e "$data_dir/$name<" "$launch_agents"/*.plist >/dev/null 2>&1
}

is_kept_name() {
  local name=$1 keep
  for keep in $keep_names; do
    [ "$keep" = "$name" ] && return 0
  done
  return 1
}

# Print a reason and return 1 when SUBDIR holds git work that is not safe on a remote.
git_reason() {
  local sub=$1 hit repo status tracked unpushed
  while IFS= read -r hit; do
    case "$hit" in
      */.git)
        repo=$(dirname "$hit")
        if ! status=$(git -C "$repo" -c core.fsmonitor=false status --porcelain 2>/dev/null); then
          printf 'git status failed in %s' "$repo"; return 1
        fi
        tracked=$(printf '%s\n' "$status" | grep -v -e '^??' -e '^$' || true)
        if [ -n "$tracked" ]; then
          printf 'uncommitted tracked changes in %s' "$repo"; return 1
        fi
        if ! unpushed=$(git -C "$repo" log --branches --not --remotes --oneline 2>/dev/null); then
          printf 'git log failed in %s' "$repo"; return 1
        fi
        ;;
      */HEAD)
        # A bare repo has no work tree but can hold commits that no remote has.
        repo=$(dirname "$hit")
        [ -d "$repo/objects" ] && [ -d "$repo/refs" ] || continue
        if ! unpushed=$(git --git-dir="$repo" log --branches --not --remotes --oneline 2>/dev/null); then
          printf 'git log failed in bare repo %s' "$repo"; return 1
        fi
        ;;
      *) continue ;;
    esac
    if [ -n "$unpushed" ]; then
      printf '%s commit(s) on no remote in %s' "$(printf '%s\n' "$unpushed" | wc -l | tr -d ' ')" "$repo"
      return 1
    fi
  done < <(find "$sub" \( -name .git -print -prune \) -o \( -type f -name HEAD -print \) 2>/dev/null)
  return 0
}

cutoff_ref="$work_dir/cutoff"
touch -t "$(date -r $(( $(date +%s) - days * 86400 )) +%Y%m%d%H%M.%S)" "$cutoff_ref" || exit 2

scanned=0 active=0 kept=0 recent=0 eligible=0
deleted=0 deleted_kb=0 skipped=0 skipped_kb=0 failed=0

note "start data=$data_dir days=$days"
for dir in "$data_dir"/*/; do
  dir=${dir%/}
  name=$(basename "$dir")
  [ -d "$dir" ] && [ ! -L "$dir" ] || continue
  scanned=$((scanned + 1))
  if [ -e "$state_dir/$name.meta" ]; then
    active=$((active + 1))
    continue
  fi
  if is_kept_name "$name" || referenced_by_launch_agent "$name"; then
    kept=$((kept + 1))
    log KEEP-SERVICE - "$dir" "service folder"
    continue
  fi
  if [ -n "$(find "$dir" -newer "$cutoff_ref" -print 2>/dev/null | head -n 1)" ]; then
    recent=$((recent + 1))
    continue
  fi
  eligible=$((eligible + 1))
  while IFS= read -r sub; do
    [ -n "$sub" ] || continue
    kb=$(size_kb "$sub")
    if ! reason=$(git_reason "$sub"); then
      skipped=$((skipped + 1)); skipped_kb=$((skipped_kb + kb))
      log SKIP-GIT "$kb" "$sub" "$reason"
      continue
    fi
    if [ "$dry_run" = 1 ]; then
      deleted=$((deleted + 1)); deleted_kb=$((deleted_kb + kb))
      log WOULD-DELETE "$kb" "$sub"
    elif rm -rf -- "$sub" 2>/dev/null && [ ! -e "$sub" ]; then
      deleted=$((deleted + 1)); deleted_kb=$((deleted_kb + kb))
      log DELETED "$kb" "$sub"
    else
      failed=$((failed + 1))
      log DELETE-FAILED "$kb" "$sub"
    fi
  done < <(find "$dir" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort)
done

if [ "$dry_run" = 1 ]; then verb="would delete"; else verb="deleted"; fi
note "summary: $scanned task folders, $active active (.meta), $kept service, $recent modified within $days days, $eligible finished and idle"
note "summary: $verb $deleted subdirectories, $(human "$deleted_kb"); skipped $skipped with unsaved git work, $(human "$skipped_kb"); $failed failed"
[ "$failed" -eq 0 ]
