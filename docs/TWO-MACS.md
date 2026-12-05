# Work across two Macs

This guide is for a fresh Claude session on the MacBook Pro. The Mac Studio runs the primary Firstmate. The MacBook runs a separate remote secondmate home.

## Finish setup

1. Follow the [fresh Mac setup](../README.md#fresh-claude-session-on-a-new-mac) through installation, login, and verification.
2. Read the [agent handover](AGENT-HANDOVER.md) and the actual instructions on the MacBook.

## Connect the homes

The primary routes work to a whole remote home over SSH. The remote home owns its projects, backlog, and workers. Individual workers are not placed remotely.

1. Read [Secondmate routes](https://github.com/karanmrn/firstmate/blob/main/docs/configuration.md#secondmate-routes-datasecondmatesmd) and [remote routes](https://github.com/karanmrn/firstmate/blob/main/docs/configuration.md#remote-routes-and-validation).
2. Check that the reviewed Firstmate revision supports remote secondmates. Follow [remote secondmate setup](https://github.com/karanmrn/firstmate/blob/main/docs/remote-secondmates.md) for prerequisites, provisioning, and launch.
3. Read the [secondmate provisioning skill](https://github.com/karanmrn/firstmate/blob/main/.agents/skills/secondmate-provisioning/SKILL.md), including its backlog handoff contract.
4. Ask the captain to copy the private handover folder into `data/handover/` inside the seeded MacBook Firstmate home.
5. Read that folder before accepting work. Keep its contents private and out of Git.
6. Use the supported [backlog handoff](https://github.com/karanmrn/firstmate/blob/main/docs/remote-secondmates.md#backlog-handoff) to transfer queued work.

## Ownership and safety

- Assign each task to one machine. Never run the same project task in two homes.
- Coordinate changes through GitHub pull requests and the shared backlog handoff.
- Run only one supervisor in each home.
- Keep one shared no-mistakes daemon per machine. Do not restart it while other work uses it.
- Do not copy the Studio's entire `data/`, `config/`, credentials, or runtime state into the MacBook home.
- Keep private briefings, credentials, and backlog contents out of this public repository.

## T3 Code and Rex

The captain also raises pull requests from T3 Code threads in Rex terminals on both Macs. A T3 thread is a task, so the one-task-per-machine rule applies to it.

- Record the owning Mac in the Firstmate backlog before you start a T3 thread.
- Start the thread on the Mac that owns the task. Never run the same task on both Macs.
- Keep T3 threads out of Firstmate worker worktrees and out of the checkout Firstmate operates from.
- Each Mac runs its own Rex server and T3 home. Remote access shows the other Mac's sessions but does not move a task.

See [Rex and T3 Code](REX-T3.md) for installation, the Rex server, and remote access.
