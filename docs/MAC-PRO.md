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
