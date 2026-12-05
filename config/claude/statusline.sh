#!/usr/bin/env bash
# Claude Code status line: model | quota per harness | ctx used (tokens) | session cost.
# Quota comes from data/deck/quota.line (refreshed by data/deck/quota.sh; refreshed here in
# the background when older than 5 min). Context and cost are read from Claude Code's stdin JSON
# and sit at the right end of the line.
set -u
DECK="${FM_DECK_DIR:-${FM_HOME:-$HOME/karan-agent-workspace}/data/deck}"
LINE="$DECK/quota.line"
input=$(cat)
model=$(printf '%s' "$input" | jq -r '.model.display_name // "claude"')
used=$(printf '%s' "$input" | jq -r '.context_window.used_percentage // empty')
size=$(printf '%s' "$input" | jq -r '.context_window.context_window_size // empty')
ctx=""
if [ -n "$used" ]; then
  ctx=$(printf 'ctx %.0f%%' "$used")
  if [ -n "$size" ] && [ "$size" -gt 0 ] 2>/dev/null; then
    usedk=$(awk -v u="$used" -v s="$size" 'BEGIN{printf "%.0f", u*s/100/1000}')
    ctx="$ctx (${usedk}k/$((size/1000))k)"
  fi
fi
cost=$(printf '%s' "$input" | jq -r '.cost.total_cost_usd // empty')
spend=""; [ -n "$cost" ] && spend=$(printf '$%.2f' "$cost")
quota=""
if [ -f "$LINE" ]; then
  age=$(( $(date +%s) - $(stat -f %m "$LINE" 2>/dev/null || echo 0) ))
  quota=$(head -c 200 "$LINE" | tr -d '\n')
  # A refresh that died leaves its lock behind; treat a lock older than 2 min as stale.
  lock="$LINE.refreshing"
  if [ -f "$lock" ] && [ $(( $(date +%s) - $(stat -f %m "$lock" 2>/dev/null || echo 0) )) -gt 120 ]; then
    rm -f "$lock"
  fi
  if [ "$age" -gt 120 ] && ! [ -f "$lock" ]; then
    ( touch "$lock"; bash "$DECK/quota.sh" 60 once >/dev/null 2>&1; rm -f "$lock" ) >/dev/null 2>&1 &
  fi
  # Say plainly when the numbers are old instead of showing them as current.
  if [ "$age" -gt 900 ]; then
    quota="$quota (stale $((age/60))m)"
  fi
else
  quota="quota: run data/deck/quota.sh"
fi
# Session name, at the right end: stdin field when Claude Code sends one, else the
# name Claude Code keeps for this session under ~/.claude/sessions (set with /rename).
sname=$(printf '%s' "$input" | jq -r '.session_name // .name // .title // empty')
if [ -z "$sname" ]; then
  sid=$(printf '%s' "$input" | jq -r '.session_id // empty')
  if [ -n "$sid" ]; then
    for f in "$HOME"/.claude/sessions/*.json; do
      [ -f "$f" ] || continue
      if grep -q "\"sessionId\":\"$sid\"" "$f" 2>/dev/null; then
        sname=$(jq -r '.name // empty' "$f" 2>/dev/null); break
      fi
    done
  fi
fi
out="$model"
[ -n "$quota" ] && out="$out | $quota"
[ -n "$ctx" ] && out="$out | $ctx"
[ -n "$spend" ] && out="$out | $spend"
[ -n "$sname" ] && out="$out | $sname"
printf '%s' "$out"
