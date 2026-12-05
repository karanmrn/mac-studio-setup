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
- Rex Beta updated itself on 2026-12-05 from 0.1.0-preview.19 to 1.0.1 (build 2304) on the preview channel. Homebrew's stable Rex is 1.0.0 (build 2275).
- The running Rex server is still 0.1.0-preview.19. It changes to the new version only when the server restarts. Nobody restarted it, because a restart ends its sessions.
- The Rex server runs in the app's bundled mode with automatic restart. No Rex LaunchAgent is installed.
- The installer added `~/.config/rex/init.lua` and the Herdr look. See [Rex like Herdr](#rex-like-herdr).
- No Rex agent skill, agent hook or terminfo entry is set up.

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
   If Rex was closed during `install.sh`, keep Rex open and run `bash install.sh --config-only` to apply the [Herdr look](#apply-the-herdr-look).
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

## Rex like Herdr

Rex on both Macs looks and works like Herdr. The keys use Herdr's `ctrl+b` prefix, and the look copies Herdr's Catppuccin theme and the WezTerm font.
Agents are listed down the left side, with one tab for each task, as in Herdr.

![Herdr in WezTerm on the left, Rex with this config on the right](images/herdr-vs-rex.png)

The Herdr pane in this picture is blurred because it held private work.

| File in this repo | Installed to | What it sets |
| --- | --- | --- |
| `config/rex/init.lua` | `~/.config/rex/init.lua` | Herdr's keys, and a resize mode |
| `config/rex/catppuccin-mocha` | `~/.config/rex/themes/catppuccin-mocha` | Catppuccin Mocha, as a Ghostty theme file |
| `config/rex/look.txt` | Rex preferences, through the Rex app | Theme, font, spacing, sidebar layout and agent list |

### Apply the Herdr look

`install.sh` copies the two files the same way it copies Herdr's config. It keeps an existing file and backs it up only when you pass `--replace-config`.
If the Rex server runs, the installer runs `rex config reload`. It never starts a Rex server.

The look lives in Rex's own settings, not in `init.lua`. The installer applies it through the open Rex app with `rex do`, one line of `config/rex/look.txt` at a time.

1. The installer saves Rex's preferences to `~/.local/state/mac-studio-setup/backups/<time>/rex-preferences.plist`.
2. It turns on Rex's Remote Control setting. Rex refuses `rex do` app actions without it.
3. It imports the theme, then sets each other line of `look.txt`, such as the font, padding and sidebar.
4. It sets Remote Control back to its earlier value. An exit trap does this too when the installer fails or is stopped.
5. It writes `~/.local/state/mac-studio-setup/rex-look.sha256` so that a rerun leaves the look alone.

Remote Control lets other clients and `rex do` drive the Rex app. The installer never leaves it on.
When Rex is closed, the installer skips the look and says so. Open Rex and run `bash install.sh --config-only`.
A rerun keeps changes you make in Rex Settings. When `config/rex` changes, `bash install.sh --config-only --replace-config` applies the new look.
`--replace-config` also replaces the other configs the installer owns, such as Herdr's `config.toml`. Read the dry run first.

### Look

| Herdr or WezTerm setting | Value | Rex setting |
| --- | --- | --- |
| Herdr `[theme] name = "catppuccin"` | Catppuccin Mocha | Imported theme `catppuccin-mocha` |
| Herdr `auto_switch = false` | Always dark | Appearance: Dark |
| WezTerm font | JetBrainsMono Nerd Font, 14 pt | Terminal font and size |
| WezTerm `line_height = 1.08` | 8 percent taller lines | Line height: 8 |
| WezTerm `window_padding` | 14 pt left and right, 12 pt top and bottom | Padding X: 14, Padding Y: 12 |
| Herdr sidebar and chrome in theme colours | Dark, see-through chrome | Style: Glass, Tint: on |
| Herdr sidebar on the left | Workspaces, tabs and agents down the left | Toolbar layout: Left |
| Herdr panes have no title bar | No pane headers | Pane headers: Hidden |
| Herdr key help after the prefix | Keys listed after `ctrl+b` | Show Key Sequence Hints: on |
| Herdr agent rows with a state dot | Each agent's state, idle agents too | Tab activity: on, Idle in Activity: on, Tab icon colour: Always |
| Herdr `agent_panel_sort = "spaces"` | Agents grouped by workspace | Activity by Session |

### Layout

Rex's sidebar shows one list at a time. `ctrl+b a` switches between the agents list, which Rex calls Activity, and the sessions list with their tabs.
The agents list is what Herdr shows under "agents". Each row has the program's icon, the tab name, the state and the time.
Rex knows agent programs by name, so Claude Code, Codex and Grok Build each get their own icon.
Name each tab after its task, as Firstmate does in Herdr, with `ctrl+b shift+t`.
The Claude Code status line comes from Claude Code's own settings, so it looks the same in Rex.

### Keys

Press `ctrl+b`, let go, then press the key. Press `ctrl+b` twice to send one `ctrl+b` to the program.
Run `rex keymap` to see the keys the server loaded. After you press `ctrl+b`, Rex lists the keys that can follow. `ctrl+b ?` opens the command palette with every action.
Rex's own `cmd` shortcuts still work.

| Herdr action | Herdr key | Rex key | Rex action |
| --- | --- | --- | --- |
| Focus pane left, down, up, right | `prefix+h/j/k/l` | `ctrl+b h/j/k/l` | `pane.focus.left` and so on |
| Next, previous pane | `prefix+tab`, `prefix+shift+tab` | `ctrl+b tab`, `ctrl+b shift+tab` | `pane.focus_next`, `pane.focus_previous` |
| Swap pane left, down, up, right | `prefix+shift+h/j/k/l` | `ctrl+b shift+h/j/k/l` | `pane.move.left` and so on |
| Split, new pane below | `prefix+"` | `ctrl+b "` | `pane.split` down |
| Split, new pane right | `prefix+%` | `ctrl+b %` | `pane.split` right |
| Zoom pane | `prefix+z` | `ctrl+b z` | `pane.zoom` |
| Close pane | `prefix+x` | `ctrl+b x` | `pane.close` |
| Rename pane | `prefix+shift+p` | `ctrl+b shift+p` | `pane.rename` |
| Resize mode | `prefix+r` | `ctrl+b r`, then `h/j/k/l` or arrows, `=` to balance, Esc or Enter to leave | `resize` mode with `pane.resize` |
| Copy mode | `prefix+y` | `ctrl+b y` | `pane.copy_mode.enter` |
| New tab | `prefix+c` | `ctrl+b c` | `client.tab.new` |
| Close tab | `prefix+&` | `ctrl+b &` | `client.tab.close` |
| Next, previous tab | `prefix+n`, `prefix+p` | `ctrl+b n`, `ctrl+b p` | `client.tab.next`, `client.tab.previous` |
| Go to tab 1 to 9 | `prefix+1..9` | `ctrl+b 1..9` | `client.tab.goto` |
| Rename tab | `prefix+shift+t` | `ctrl+b shift+t` | `client.tab.rename` |
| Workspace picker | `prefix+w` | `ctrl+b w` | `session.switch` |
| Go to an agent or terminal | `prefix+g` | `ctrl+b g` | `pane.go_to` |
| Jump to the agent that wants you | `prefix+o` | `ctrl+b o` | `pane.view_activity` |
| New, rename, close workspace | `prefix+shift+n/w/d` | `ctrl+b shift+n/w/d` | `session.new`, `session.rename`, `session.close` |
| Toggle sidebar | `prefix+b` | `ctrl+b b` | `client.sidebar.toggle` |
| Agents list or workspaces list | Both always show | `ctrl+b a` | `client.sidebar.activity.toggle` |
| Settings | `prefix+s` | `ctrl+b s` | `client.settings` |
| Reload config | `prefix+shift+r` | `ctrl+b shift+r` | `client.config.reload` |
| Key help | `prefix+?` | Press `ctrl+b` and wait. `ctrl+b ?` opens the command palette | Show Key Sequence Hints setting, `client.palette.toggle` |
| Detach, leave everything running | `prefix+q` | `ctrl+b q` | `client.window.close`. Sessions keep running. |

#### Launchers

| Key | Action | What it does |
| --- | --- | --- |
| `ctrl+b f` | `firstmate_rex` | Opens a FirstMate tab with `FM_BACKEND=rex fm`. |
| `ctrl+b d` | `devin_model` | Lists the models from `devin models`, then opens Devin in a new tab in the current folder. |

The `"`, `%`, `&` and `?` keys are written as `shift+'`, `shift+5`, `shift+7` and `shift+/` in `init.lua`. Those are the US-layout keys.

### Not available in Rex

| Herdr feature | Why there is no Rex equivalent |
| --- | --- |
| Workspaces and agents in the sidebar at the same time | Rex shows one list at a time. `ctrl+b a` switches between them. |
| The Git branch under each workspace name | Rex shows the session name only. |
| Agent rows with "harness · role" in teal and blue (`[ui.sidebar.agents]`) | Rex has no setting for the rows or their colours. A row shows the program icon, tab name, state and time. |
| The `role` metadata that Firstmate reports | Rex has no pane metadata that the sidebar shows. |
| Coloured state dots, green for idle and yellow for busy | Rex writes the state as a word, such as Idle or Blocked, under the tab name. |
| A tab bar along the top while the sidebar shows | Rex puts the tabs either along the top or in the sidebar, not both. This setup puts them in the sidebar. |
| The "new" and "menu" links and the collapse arrow | Rex has its own `+` button and sidebar button at the top of the sidebar. |
| Navigate mode keys inside the workspace picker (`up`, `down`, `h/j/k/l`) | Rex's pickers have their own keys: type to filter, arrows to move, Enter to open. |
| `prefix+o` jumps straight to the notification target | `ctrl+b o` opens the Activity list. Choose the agent there. |
| Swap panes | `pane.move` moves the pane past its neighbour. With two panes, this is the same as a swap. |
| Edit scrollback in `$EDITOR` (`prefix+e`) | Rex has no such action. Use copy mode. |
| New Git worktree (`prefix+shift+g`) | Rex has no worktree feature. T3 Code and Firstmate create worktrees. |
| Herdr plugins such as `persiyanov.reviewr` | Rex has no plugin system for the app. |
| Herdr agent integrations (`herdr integration`) | `rex skill setup` is the nearest. It is optional, and the installer does not run it. |
| WezTerm opacity 0.8 and blur 50, with the desktop glow showing through | Rex has window transparency and blur under Advanced customization in its Appearance settings. No `rex do` action sets them, so set them by hand if you want them. |
| Fallback fonts Hack Nerd Font, JetBrains Mono, Menlo | JetBrainsMono Nerd Font has the Nerd Font icons. Rex falls back to the system fonts for other characters. |

## Verify

`bash verify.sh` checks that `t3 --version` works, that `T3 Code (Nightly).app` exists, and that the Rex CLI reports its version.
It also checks that `~/.config/rex/init.lua` and the theme file match `config/rex`, and that `rex config check` loads `init.lua` without errors.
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
