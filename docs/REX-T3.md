# Rex and T3 Code

The captain runs T3 Code agents inside Rex terminals on both Macs. This guide installs, configures, checks and updates them the same way on each Mac.

## Components

| Component | What it is | Installed by |
| --- | --- | --- |
| T3 Code (Nightly) | Desktop app for coding agents. It runs its own T3 server inside the app. | `t3-code@nightly` Homebrew cask |
| `t3` CLI | Standalone T3 command. The launcher `~/.local/bin/t3` runs `~/.t3/runtime/versions/<version>/t3`. | Pinned release archive, then `t3 install` |
| Rex | Terminal multiplexer with persistent sessions. | `rex-app` Homebrew cask, which also links `rex` |
| Rex server | The `Rex Server.rex` helper inside the Rex app. The `rex` command is the same binary. | Ships inside the Rex app |

### The Rex server

The Rex server owns the terminal sessions. The windows are clients, so a session survives when a window closes.
By default, the Rex app starts the server when it needs one and restarts it if it stops.
The server listens on a Unix socket at `~/Library/Application Support/rex/server.sock`. On the Studio, its logs show only that Unix listener. Tailscale serving adds network access.
`rex server install` makes the server start on its own at boot. Homebrew's uninstall step removes that LaunchAgent (`com.superlogical.rex.server.*`).

### The T3 home

T3 keeps its state in `~/.t3`. Treat everything in it as machine-local.

| Path | Contents |
| --- | --- |
| `bin/t3` | Shim that the desktop app writes. It runs the CLI bundled in the app. |
| `runtime/versions/` | Standalone CLI versions that `t3 install` and `t3 update` download |
| `tools/` | Helper tools that T3 downloads, such as `cloudflared` for T3 Connect |
| `service.env` | Settings for the T3 background service. Private. |
| `userdata/` | Projects, threads and sign-in state. Private. |
| `worktrees/` | Git worktrees that T3 creates for its agent threads |

## Studio state on 2026-12-05

These facts come from a read-only inspection of the Mac Studio.

- T3 Code (Nightly) 0.1.14-nightly.20261205.5748 is installed outside Homebrew. The `t3` launcher runs 0.1.14-nightly.20261203.5637.
- The T3 background service is not installed. T3 Connect is on. LAN access is off.
- Rex Beta 0.1.0-preview.19 (build 1973) is installed from the preview channel. Homebrew's stable Rex is 1.0.0 (build 2275).
- The Rex server runs in the app's bundled mode with automatic restart. No Rex LaunchAgent is installed.
- No Rex config file, agent skill, agent hook or terminfo entry is set up.

## Install

`bash install.sh` installs both apps and the `t3` CLI. Run `bash install.sh --dry-run` first to see the plan.

- The installer skips a cask when the app is already in `/Applications`. It treats `Rex Beta.app` as an existing Rex install.
- The `t3` CLI comes from a pinned release archive with a SHA-256 check. The installer refuses archives that contain links or paths outside the release folder.
- The installer runs `t3 install` from the unpacked release. That writes the same launcher that `t3 update` replaces later.
- An existing `t3` command is never replaced, even with `--upgrade`. `t3 update` keeps it current.
- The installer does not start a Rex or T3 service, install hooks, or sign in.

## Configure each Mac

Do these steps by hand on each Mac after installation.

1. Open T3 Code (Nightly). Sign in, and connect the agent providers you use.
2. Run `t3 status` to see the service and remote-access settings.
3. Open Rex once so it starts its server. Run `rex server status`.
4. Optional: run `rex server install` so that the server starts at boot. This starts a background service. Decide first whether this Mac needs sessions to survive a logout.
5. Optional: run `rex skill setup` to teach Claude Code and Codex to use Rex. It adds hooks to `~/.claude/settings.json` and `~/.codex/hooks.json`. Review them as you would review any hook.
6. Optional: run `rex terminfo setup` to install the `xterm-rex` terminal entry and its ssh guard.
7. Run `bash verify.sh`.

Run `t3 up` only when this Mac needs remote access to its T3 server. Read its prompts. Without a terminal, `t3 up` can restart the service and stop running agent turns.

### Move the Studio from Rex Beta to Rex

The Studio still runs Rex Beta from the preview channel. Move it to the stable cask so both Macs run the same Rex. The captain does this by hand.

1. Run `rex ls` in Rex Beta and finish or record the sessions you need. Sessions end when the Beta server stops.
2. Quit Rex Beta.
3. Run `brew install --cask rex-app`.
4. Open Rex and run `rex server status`.
5. Move `/Applications/Rex Beta.app` to the Trash after Rex works.

Both apps use the bundle ID `com.superlogical.rex`, so Rex keeps the Beta settings.

## Verify

`bash verify.sh` checks that `t3 --version` works, that `T3 Code (Nightly).app` exists, and that the Rex CLI reports its version.
The Rex check uses `rex` on `PATH` first. Then it tries the helper inside `Rex.app` and `Rex Beta.app`. It passes `--autostart=false`, so it never starts a server.
Check sign-in, `t3 status` and `rex server status` yourself.

## Update

- Rex updates itself through its in-app updater. T3 Code (Nightly) updates itself on the nightly channel. `brew upgrade` skips both casks because they update themselves.
- `scripts/update-all.sh` runs `t3 update` with no input and a 300-second limit. It does not pass `--yes`, so it never restarts the T3 background service while agents run.
- If a Mac has the T3 background service, run `t3 service restart` after an update when no agent turns are running.
- The daily update log reports the `t3` and `rex` versions.
- To change the pinned `t3` bootstrap version, update `T3_VERSION`, `T3_URL` and `T3_SHA256` in `config/portable-versions.sh`. Take the digest from the release's `SHA256SUMS` file.

## Use both Macs with Firstmate

The [two-Mac rules](TWO-MACS.md) apply to T3 Code threads as they apply to Firstmate workers.

- Give each task to one Mac. Start its T3 thread on that Mac. Never run the same task in T3 Code on both Macs.
- Record the owning Mac in the Firstmate backlog before you start a T3 thread. Then Firstmate does not give the same task to a worker.
- Let T3 create its own worktrees under `~/.t3/worktrees`. Do not point a T3 thread at a Firstmate worker's worktree or at the checkout Firstmate operates from.
- Raise pull requests from T3 Code as usual. Merge authority does not change. Firstmate and the captain still decide merges.
- Each Mac runs its own Rex server and its own T3 home. Do not copy `~/.t3`, `~/Library/Application Support/rex` or Rex preferences between Macs.

### Reach the other Mac

Remote access only shows the other Mac's sessions. The task still belongs to the Mac whose server runs it.

- Rex: turn on Tailscale serving on the Mac that hosts the sessions with `rex server tailscale on`. On the other Mac, run `rex hosts add <label> <endpoint>`. Then use `rex -S <label> ls` to list its sessions.
- T3 Code: use T3 Connect, or link the other Mac with `t3 environment link <url> --pairing-code <code>`. Run `t3 pair` on the other Mac to get the code. Agents in a linked environment run on that Mac.

## Secrets

Never commit sign-in state, pairing codes or service settings. Each Mac gets its own values when you sign in. See [secret locations](SECRETS.md#rex-and-t3-code).
