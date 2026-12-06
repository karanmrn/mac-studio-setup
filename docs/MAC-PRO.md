# Mac Pro checklist

The portable installer provides the core workflow. It cannot copy every Studio account, service, or private setting.

1. Follow the fresh Mac instructions in the [README](../README.md). Run the dry run before installation.
2. Sign in to GitHub, Codex, Claude, Devin, and other services you use. Check each account's access.
3. Transfer required private credentials and custom skills through a private channel. Do not commit them.
4. Review the [Herdr guide](HERDR.md), plugin inventory, shortcut settings, and the [two-Mac ownership rules](TWO-MACS.md).
   Configure Rex, the Rex server, and T3 Code with [Rex and T3 Code](REX-T3.md).
5. Review the LaunchAgent templates in `config/launchagents`. They are not installed automatically.
   Set up the Opus 5.5 orchestrator and the status line with [Opus orchestrator](OPUS-ORCHESTRATOR.md).
6. Enable only the services this Mac owns. Do not run duplicate supervisors, sync schedules, or runners without coordination.
7. Run `bash verify.sh` and check the services and shortcuts you chose to enable.

## LaunchAgent templates

The templates record the Studio's schedules and runner settings. Replace `__HOME__`, `__SETUP_ROOT__`, and `__FM_HOME__` with absolute paths. XML-escape the paths. Review each executable and log directory before placing a plist in `~/Library/LaunchAgents`.

The update agent runs daily at 06:30. It includes the [kstack daily sync](UPDATING.md#kstack-daily-sync). The repo sync agent sends a Firstmate inbox request every 172800 seconds. Its request includes merge instructions. Review that authority before enabling it. Create the repo sync log directory first.

The runner-up and PubMax templates require their own executables, credentials, registrations, and runtime data. The templates do not provision those dependencies. The older PubMax runner and v2 runner use different supervisors. Review which service is needed. The v2 installer also requires its Colima profile and image. See the [runner instructions](../README.md#optional-pubmax-runner).

Install and load an agent only after you have checked its dependencies and ownership. LaunchAgents are not part of the one-command portable installation.

## Weekly lab prune

The Studio installer (`bash install.sh --studio`) loads `com.firstmate.lab-prune`. To install it alone, run `bash scripts/install-lab-prune.sh`. Add `--dry-run` to see the rendered plist first.
The agent runs `scripts/lab-prune.sh` on Sundays at 05:00. It looks at each folder in `$FM_HOME/data` that has no `$FM_HOME/state/<task>.meta`.
When nothing in such a folder changed for 7 days, it deletes the subdirectories. It keeps the top-level reports, logs, and briefs.
It skips a subdirectory that holds a git repo with uncommitted tracked changes or with commits on no remote.
It never touches `archive`, `backups`, `deck`, `repo-auto-sync`, or a folder that a plist in `~/Library/LaunchAgents` points into.
Every deletion and skip goes to `~/Library/Logs/mac-studio-setup/lab-prune.log` with its size.

To see what the prune would delete, run `bash scripts/lab-prune.sh --dry-run`. This deletes nothing.
