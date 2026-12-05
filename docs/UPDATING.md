# Update the portable setup

Portable updates repeat reviewed pins. They do not restart Herdr or a shared pipeline daemon.

1. Fetch the new reviewed setup commit from Firstmate.
2. Fetch its bootstrap with the authenticated command in the README.
3. Run that bootstrap with `--ref <commit> --dry-run --upgrade`.
4. Stop local workers and builds before installing changed tools.
5. Run the bootstrap with `--ref <commit> --upgrade`.
6. Run `verify.sh` from that setup revision.
7. Review any new or changed hooks through Codex before starting supervision.

Existing configs remain intact unless you pass `--replace-config`.
Review the diff before requesting replacement.
The installer preserves Firstmate clones at another revision and refuses to update them implicitly.
Use the clone's owned `bin/fm-update.sh` procedure when its current contract permits the update.

Existing custom skills remain intact. The portable installer does not run the full catalog updater.
See [skill preservation](PORTABLE-SKILLS.md) for source metadata.

## Daily fleet update

Run `scripts/update-all.sh --dry-run` to see the planned update categories without changing files or running updates.
Run `scripts/update-all.sh` to update the daily fleet. `--studio` selects the same update.
The script updates Homebrew, global npm packages, installed tool updaters, skills, gstack, Claude plugins, and Firstmate.
It excludes `npm` and `prime-agent` from the individual npm package updates.
It skips the no-mistakes update when its status reports a running pipeline.
Every command in the script reads from `/dev/null`, so no prompt can stop the run.
Each tool updater runs through `scripts/noninteractive-upgrade.py` with a 300-second limit.
`hermes` and `uv` get 900 seconds. `UPDATE_ALL_TIMEOUT` and `UPDATE_ALL_LONG_TIMEOUT` change these limits.
When a limit expires, the script stops that updater and its child processes, writes one log line, and continues.
`devin update` exits with no output when it has no terminal. The script gives it a pseudo-terminal that receives only end of file.
The script updates opencode through the installer that owns it: `opencode upgrade --method curl` for `~/.opencode/bin`, or `vp update -g opencode-ai` for a Vite+ copy.
A grok sign-in error, or a 404 from the grok release server, writes one line: `grok: needs sign-in: grok login`.
A cursor-agent sign-in error writes `cursor-agent: needs sign-in: cursor-agent login`.
A GitHub API 403 during a release check, usually a rate limit, writes one line instead of a stack trace.
The script uses the same `PATH` order as the login shell. Stale Vite+ copies of grok and opencode come last.
It runs `t3 update` with no input and without `--yes`, so the update never restarts the T3 background service.
Rex and T3 Code (Nightly) update themselves in-app. See [Rex and T3 Code](REX-T3.md#update).
The updater can continue after errors. Check `~/karan-agent-workspace/data/deck/update-all.log` for each step.
`FM_HOME` and `FM_DECK_DIR` can change the Firstmate directory and log location.
The broad updater does not have the portable installer's guarantees. Stop shared work before running it.

Run `scripts/update-all.sh --pinned --dry-run` to preview the reviewed pins.
Run `scripts/update-all.sh --pinned` to repeat the portable upgrade.
