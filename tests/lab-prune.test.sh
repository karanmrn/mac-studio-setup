#!/bin/bash
# Exercise scripts/lab-prune.sh against a throwaway Firstmate home.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PRUNE="$ROOT/scripts/lab-prune.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/lab-prune-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

fail=0
pass() { printf 'PASS: %s\n' "$1"; }
bad() { printf 'FAIL: %s\n' "$1"; fail=1; }
expect_present() { if [ -e "$1" ]; then pass "$2"; else bad "$2 ($1 missing)"; fi; }
expect_absent() { if [ ! -e "$1" ]; then pass "$2"; else bad "$2 ($1 still exists)"; fi; }
expect_log() { if grep -q -- "$1" "$LOG"; then pass "$2"; else bad "$2 (no log line '$1')"; fi; }

FM="$T/fm"; D="$FM/data"; S="$FM/state"; AGENTS="$T/LaunchAgents"; LOG="$T/logs/lab-prune.log"
mkdir -p "$D" "$S" "$AGENTS" "$T/outside"
git init -q --bare "$T/remote.git"
make_repo() { # make_repo PATH: a clone of the shared remote with one pushed commit
  git clone -q "$T/remote.git" "$1" 2>/dev/null
  git -C "$1" checkout -q -b "b$RANDOM$RANDOM"
  echo base > "$1/file"; git -C "$1" add file; git -C "$1" commit -q -m base
  git -C "$1" push -q origin HEAD
}

# 1. Active task: its .meta exists.
mkdir -p "$D/active/work"; touch "$S/active.meta"
# 2. Finished task with a plain subdirectory and top-level reports.
mkdir -p "$D/done-plain/build/deep"; echo report > "$D/done-plain/report.md"; echo log > "$D/done-plain/run.log"
mkdir -p "$D/done-plain/.validation"
# 3. Finished task with a clean, pushed repo and an untracked file.
mkdir -p "$D/done-clean"; make_repo "$D/done-clean/repo"; echo scratch > "$D/done-clean/repo/untracked.txt"
# 4. Finished task with an uncommitted tracked change in a nested repo.
mkdir -p "$D/done-dirty/wt"; make_repo "$D/done-dirty/wt/nested"; echo changed >> "$D/done-dirty/wt/nested/file"
# 5. Finished task with a commit on no remote.
mkdir -p "$D/done-unpushed"; make_repo "$D/done-unpushed/repo"
echo more >> "$D/done-unpushed/repo/file"; git -C "$D/done-unpushed/repo" commit -q -am local
# 6. Finished task with a bare repo that holds a local-only branch.
mkdir -p "$D/done-bare"; git clone -q --bare "$D/done-unpushed/repo" "$D/done-bare/mirror.git" 2>/dev/null
git --git-dir="$D/done-bare/mirror.git" remote remove origin
# 7. Finished task touched recently.
mkdir -p "$D/done-recent/sub"
# 8. Service folders: a built-in keep name and one used by a LaunchAgent.
mkdir -p "$D/deck/sub" "$D/runner-home/work"
printf '<string>%s/runner-home/run.sh</string>\n' "$D" > "$AGENTS/com.example.runner.plist"
# 9. A symlinked subdirectory must not be followed or removed through.
mkdir -p "$D/done-link/real"; echo keep > "$T/outside/precious"; ln -s "$T/outside" "$D/done-link/outside"

# Age everything except done-recent past the 7-day cutoff without following symlinks.
find "$D" "$S" -exec touch -h -t 202601010000 {} +
touch "$D/done-recent/sub/new-file"

run_prune() { LAB_PRUNE_LAUNCH_AGENTS="$AGENTS" FM_HOME="$FM" bash "$PRUNE" --log "$LOG" "$@"; }

# Dry run deletes nothing.
dry_out=$(run_prune --dry-run)
expect_present "$D/done-plain/build" "dry run keeps the eligible subdirectory"
expect_log 'dry-run WOULD-DELETE' "dry run logs what it would delete"
if grep -q 'summary: would delete' <<< "$dry_out"; then pass "dry run prints a summary"; else bad "dry run summary"; fi
if [ -n "$(find "$D/done-clean" -newer "$S/active.meta" -print | head -n 1)" ]; then
  bad "dry run changed an mtime inside a checked repo"
else
  pass "dry run leaves folder mtimes unchanged"
fi

# Real run.
: > "$LOG"
run_prune >/dev/null
expect_present "$D/active/work" "active task keeps its subdirectory"
expect_absent "$D/done-plain/build" "finished idle task loses its subdirectory"
expect_absent "$D/done-plain/.validation" "hidden subdirectories are pruned too"
expect_present "$D/done-plain/report.md" "top-level report is kept"
expect_present "$D/done-plain/run.log" "top-level log is kept"
expect_absent "$D/done-clean/repo" "clean pushed repo with only untracked files is pruned"
expect_present "$D/done-dirty/wt/nested/file" "uncommitted tracked change blocks deletion"
expect_log 'SKIP-GIT.*done-dirty/wt (uncommitted tracked changes' "dirty skip is logged with its reason"
expect_present "$D/done-unpushed/repo" "unpushed commit blocks deletion"
expect_log 'SKIP-GIT.*on no remote' "unpushed skip is logged with its reason"
expect_present "$D/done-bare/mirror.git" "bare repo with local-only commits is kept"
expect_present "$D/done-recent/sub" "recently modified task is left alone"
expect_present "$D/deck/sub" "built-in service folder is kept"
expect_present "$D/runner-home/work" "LaunchAgent service folder is kept"
expect_log 'KEEP-SERVICE.*runner-home' "service keep is logged"
expect_absent "$D/done-link/real" "real subdirectory beside a symlink is pruned"
expect_present "$T/outside/precious" "symlink target outside the folder is untouched"
expect_log 'DELETED .*done-plain/build' "deletion is logged"
if grep -qE 'DELETED +[0-9.]+ (KiB|MiB)' "$LOG"; then pass "deletion log carries a size"; else bad "deletion size"; fi

# Bad arguments are refused.
if run_prune --days x >/dev/null 2>&1; then bad "non-numeric --days is refused"; else pass "non-numeric --days is refused"; fi
if FM_HOME=relative bash "$PRUNE" --log "$LOG" >/dev/null 2>&1; then bad "relative home is refused"; else pass "relative home is refused"; fi

exit "$fail"
