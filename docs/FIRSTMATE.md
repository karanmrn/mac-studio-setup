# Firstmate roles

The primary runs in Claude Code on Claude Opus 5.5, as on the Studio. `fm` starts it.
`FM_PRIMARY=codex fm` starts a Codex primary with GPT-6.2 Sol and high reasoning instead.
The [Opus orchestrator guide](OPUS-ORCHESTRATOR.md) covers setup, sign-in, quotas, and routing.
The Firstmate checkout is `~/karan-agent-workspace` by default.
`FM_HOME` can select another absolute home at install and launch time.

Firstmate owns the task brief, project registration, worker dispatch, durable supervision, and guarded merge.
A worker owns one isolated task and reports only to its supervising Firstmate.
Merge and deployment authority remain defined by the registered task and project contracts.

The installer seeds the Herdr backend and the Studio dispatch config from `config/firstmate-home`. It never replaces a file that the home already has.
It does not migrate private captain preferences or task state.
The [workflow guide](HOW-WE-WORK.md) records startup and delivery procedures.
The clone's tracked `AGENTS.md`, `docs/configuration.md`, and `bin/fm-spawn.sh` remain authoritative.
