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
The dry run also runs `kstack.py sync --dry-run` from the current kstack checkout, without a fetch, and prints its report.
Run `scripts/update-all.sh` to update the daily fleet. `--studio` selects the same update.
The script updates Homebrew, global npm packages, installed tool updaters, skills, kstack, gstack, Claude plugins, and Firstmate.

### kstack daily sync

After `npx skills update -g`, the `kstack` step runs the [kstack](https://github.com/karanmrn/kstack) daily sync.
The sync checks each approved author for changed and new skills and opens or updates one kstack refresh pull request.
It also installs new skills and sets `"user-invocable-only"` overrides in `~/.claude/settings.json`.
kstack `INSTALL.md` ("Daily sync") describes the sync.

1. The step uses the checkout at `~/karan-agent-workspace/projects/kstack`. `KSTACK_DIR` changes this location.
2. If the checkout does not exist, the step clones `KSTACK_REPO` (default `https://github.com/karanmrn/kstack.git`) there.
3. If the checkout exists, the step fetches it and fast-forwards it to its default branch.
4. The step runs `python3 scripts/kstack.py sync` from the checkout, with a 900-second limit.

The step never changes a checkout that has local changes or is on another branch.
The log gets one summary line for each author, for example `Matt Pocock: 2 updated, 1 new`.
The log does not get the per-skill override lines.
A failure writes one line that starts with `kstack sync failed:` or `kstack sync: update failed`. The update then continues.

### Daily skill comparisons on the Studio

After installing the kstack checker and signing in to Codex with ChatGPT, create
`~/.config/kstack/daily-evaluations` on the Studio to opt in. Remove it to stop
future comparisons. The regular updater runs the comparison after sync. Dry runs skip it.

The job compares the latest master snapshot with the last observed one.
It skips intermediate edits that were reverted between runs. After a rewrite,
it uses the common ancestor. If no baseline survives, it reports a gap and
resumes from the latest first-parent change.
It checks these changes, saved proposals and fetched sync branches in a
temporary Git repository without a checkout. It uses the installed driver and
`gpt-6.3-astra` with the signed-in account allowance. Each three-case comparison
takes up to 18 model turns. A comparison can run for ten minutes. The job stops
starting comparisons after 48 minutes. The updater stops this step after an hour.

Keep one `config/kstack-cases/<name>.json` per catalogue entry, including
linked and optional skills. These regression cases and their answers are
public. Use synthetic examples. Keep private tasks, unseen evaluation cases
and model traces outside this repository.

Give each skill two or more distinct tasks that
request it by `$name` and at least one unrelated task with no skill request.
Each object in the JSON array needs a `prompt`, an exact `expected` answer and
a boolean `trigger`. The driver sees the prompt only. It checks explicit use
and answers from the guide. It cannot test an entire workflow or automatic
selection. The architecture driver also supplies the report template as text.

Specify the exact answer format in the prompt. Ask for digits only when
units would fail the check. Ask for lowercase yes or no when that is what
the answer key requires. Quote text to be counted. For a guide request,
exclude formatting. For code tokens, explicitly rule out Markdown backticks.
If a workflow requires other skills, ask about the documented rule with its
prerequisites met.
The isolated driver supplies only the guide under test.

To check coverage offline after fetching kstack, run
`python3 -I scripts/kstack-daily.py ~/karan-agent-workspace/projects/kstack --check-cases`.
The command reads both lists in `origin/master:kstack.json` and names missing
or invalid sets. It runs no model and writes no board message. The daily job
reports only the gap count and exits nonzero for gaps. Coverage is separate
from a model result. Only changes to skill directories run comparisons.
A pin change alone never downloads or executes an external skill. A skill
without cases gets only a discovery check. A malformed set skips the model.
Both remain uncovered. No proposal scripts run.

The kstack board receives aggregate counts. Held comparisons include wrong
answers, incorrect reads and ties. Unfinished checks and unsent reports retry
on the next run. The job tries each comparison once per run, even if several
proposals have the same content. After three incomplete attempts, it records
the comparison as manual and retains one copy of the input revisions.
Check the private journal. To retry manual cases, run
`python3 -I scripts/kstack-daily.py ~/karan-agent-workspace/projects/kstack --retry-manual`.
Keep `~/.local/state/kstack-daily` and the driver's traces private.
Local Git refs under `refs/kstack-daily/` keep unfinished revisions available
until the job finishes them. The job leaves the working tree and branches alone.
It cannot approve, publish or merge a change.

### Unattended behavior

The script excludes `npm` and `prime-agent` from the individual npm package updates.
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
`HOMEBREW_PREFIX` sets the Homebrew directory in that order. The default is `/opt/homebrew`. The tests set it to an empty directory, so that no host tool runs.
It runs `t3 update` with no input and without `--yes`, so the update never restarts the T3 background service.
Rex and T3 Code (Nightly) update themselves in-app. See [Rex and T3 Code](REX-T3.md#update).
The updater can continue after errors. Check `~/karan-agent-workspace/data/deck/update-all.log` for each step.
`FM_HOME` and `FM_DECK_DIR` can change the Firstmate directory and log location.
The broad updater does not have the portable installer's guarantees. Stop shared work before running it.

Run `scripts/update-all.sh --pinned --dry-run` to preview the reviewed pins.
Run `scripts/update-all.sh --pinned` to repeat the portable upgrade.
