# shellcheck shell=bash
# Source this file from an operator-owned shell. No hooks or services start here.
export PATH="$HOME/.local/bin:/opt/homebrew/opt/node@22/bin:/opt/homebrew/opt/python@3.13/libexec/bin:/opt/homebrew/bin:$PATH"
export FM_HOME="${FM_HOME:-$HOME/karan-agent-workspace}"
export FM_BACKEND="${FM_BACKEND:-herdr}"
# The Claude status line reads quota.line from this deck directory.
export FM_DECK_DIR="${FM_DECK_DIR:-$FM_HOME/data/deck}"
# Run this function inside a Herdr pane after repository and hook review.
# Firstmate runs on Claude Opus 5.5 by default. FM_PRIMARY=codex selects Codex GPT-6.2 Sol.
fm() {
  if [ "${HERDR_ENV:-}" != 1 ]; then
    printf '%s\n' 'Open Herdr first, then run fm inside its pane.' >&2
    return 1
  fi
  cd "$FM_HOME" || return
  case "${FM_PRIMARY:-claude}" in
    claude) claude --model "${FM_CLAUDE_MODEL:-claude-opus-5-5}" "$@" ;;
    codex) codex --model gpt-6.2-sol -c 'model_reasoning_effort="high"' "$@" ;;
    *) printf '%s\n' 'FM_PRIMARY must be claude or codex.' >&2; return 2 ;;
  esac
}
