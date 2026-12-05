# Opus orchestrator

On the Mac Studio, Firstmate runs in Claude Code on Claude Opus 5.5.
Opus 5.5 reads each task, writes the brief, picks a worker subscription, and supervises the worker.
The workers run on other subscriptions in Herdr panes and Treehouse worktrees.
This guide sets up the same orchestrator on another Mac, for example the Mac Pro.

The guide covers the orchestrator only. For Rex and T3 Code, see [Rex and T3 Code](REX-T3.md).

## What the installer sets up

`bash install.sh` copies these templates. The Firstmate home is `$FM_HOME`, which is `~/karan-agent-workspace` by default.

| Template in this repo | Destination | Purpose |
| --- | --- | --- |
| `config/firstmate-home/crew-dispatch.json` | `$FM_HOME/config/crew-dispatch.json` | Worker routing rules from the Studio |
| `config/firstmate-home/crew-harness` | `$FM_HOME/config/crew-harness` | Fallback worker adapter (`codex`) |
| `config/firstmate-home/backend` | `$FM_HOME/config/backend` | Runtime backend (`herdr`) |
| `config/firstmate-home/brief-include.md` | `$FM_HOME/config/brief-include.md` | Delivery reminder added to every worker brief |
| `config/firstmate-home/herdr-presentation-spaces` | `$FM_HOME/config/herdr-presentation-spaces` | Herdr presentation spaces (`off`, as on the Studio) |
| `config/firstmate-home/watched-tools.json` | `$FM_HOME/config/watched-tools.json` | Tools that Firstmate checks for updates. The installer writes the home path. |
| `config/deck/quota.sh` | `$FM_HOME/data/deck/quota.sh` | Writes `quota.line` for the status line |
| `config/claude/statusline.sh` | `~/.claude/statusline.sh` | Claude Code status line |
| `config/terminal/fleet-env.zsh` | `~/.config/mac-studio-setup/fleet-env.zsh` | The `fm` launcher and `FM_DECK_DIR` |
| `config/herdr/config.toml` | `~/.config/herdr/config.toml` | Herdr keys and the agent sidebar |

The installer seeds a Firstmate home file only when that file does not exist.
It never replaces a file in the home, also with `--replace-config`. It prints `Preserved existing Firstmate config` for each kept file.
To take a newer template into an existing home, compare the two files and copy the change yourself.

To seed a home without the full installer, run the seed step on its own:

```bash
FM_HOME="$HOME/karan-agent-workspace" bash scripts/seed-firstmate-home.sh --dry-run
FM_HOME="$HOME/karan-agent-workspace" bash scripts/seed-firstmate-home.sh
```

The templates contain no keys, tokens, account ids, or email addresses.
The setup does not copy `keys.env`, `.env`, `data/captain.md`, task state, secondmate pins, or account pins.
Move private material through a private channel only.

## Install the prerequisites

1. Complete the [fresh Mac steps](../README.md#fresh-claude-session-on-a-new-mac) through `bash install.sh`.
2. Install the no-mistakes binary: `bash install.sh --with-pipeline`. This does not start the daemon.
3. Install the Grok Build CLI with the command in [Agent CLIs](AGENTS-AND-TOOLS.md). Then run `grok update`.
4. Review the Herdr integration hooks. Then install them so the sidebar shows each pane's harness:

   ```bash
   herdr integration install claude
   herdr integration install codex
   herdr integration install grok
   ```

5. Merge the `statusLine` block from `~/.claude/settings.json.example` into `~/.claude/settings.json`. Keep your existing hooks and credentials.
6. Add `source ~/.config/mac-studio-setup/fleet-env.zsh` to your zsh configuration after review. Open a new shell.
7. Run `bash verify.sh`. Fix each `FAIL` line before you start Firstmate.

`verify.sh` checks for `claude`, `codex`, `grok`, `quota-axi`, `herdr`, `treehouse`, and `no-mistakes`.
It also checks the seeded home config, the quota deck script, the status line setting, and the Claude and Codex Herdr integrations.

## Sign in to each subscription

Complete each login yourself. Never paste a token into this repository.

| Subscription | Harness | Sign-in command | Role on the Studio |
| --- | --- | --- | --- |
| Claude Max | `claude` | `claude auth login` | Firstmate orchestrator on Opus 5.5 |
| ChatGPT with Codex | `codex` | `codex login` | Every worker in the default routing |
| Grok Build | `grok` | `grok login` | Worker when you route a task to it. Shown in the status line. |
| Cursor (optional) | `cursor-agent` | `cursor-agent login` | Not in the default routing |
| OpenCode (optional) | `opencode` | `opencode auth login` | Not in the default routing |
| Devin (optional) | `devin` | `devin auth login` | Not in the default routing |

The status line shows `or ?` until `OPENROUTER_API_KEY` is set in the environment. Keep that key in your private `keys.env`.

## Check quotas

1. Run `quota-axi` for the short quota report of each signed-in provider.
2. Run `quota-axi --full` to also see providers that are not set up.
3. Run `quota-axi --tui --refresh 1m` for a live view in a Herdr pane.

The status line reads `$FM_HOME/data/deck/quota.line`. `quota.sh` writes that file.
When the file is older than 2 minutes, the status line refreshes it in the background.
When the file is older than 15 minutes, the status line adds `(stale Nm)`.
To refresh the file by hand, run `bash "$FM_HOME/data/deck/quota.sh" 60 once`.

In the quota part, `claude 81%w 100%f` means 81% of the weekly window and 100% of the Fable window remain.
A session window shows as `s`. `codex` and `grok build` show the weekly or credits window. `or` shows the OpenRouter balance.

## Start Firstmate on Opus 5.5

1. Open WezTerm and run `herdr`.
2. In a Herdr pane, run `fm`. It starts `claude --model claude-opus-5-5` in `$FM_HOME`.
3. Review the Firstmate repository hooks when Claude Code asks you to trust them.
4. Check that the status line looks like this:

   ```text
   Opus 5.5 | claude 81%w 100%f | codex 11% | grok build 93% | or ? | ctx 23% (230k/1000k) | $4.12 | workspace
   ```

The last field is the session name. Set it with `/rename`.
To run Firstmate on Codex GPT-6.2 Sol instead, run `FM_PRIMARY=codex fm`.
To pin another Claude model, set `FM_CLAUDE_MODEL`.

The Herdr sidebar groups agents by workspace. Its second row shows the harness and the role that Firstmate reports, for example `codex · crewmate`.

## How routing picks a subscription

1. You give Firstmate a task. Firstmate writes the worker brief.
2. Firstmate reads `$FM_HOME/config/crew-dispatch.json`. It picks the rule whose `when` text fits the task best. A person or model makes this choice, not a script.
3. Firstmate starts the worker with the rule's harness, model, and effort through `bin/fm-spawn.sh`.

The Studio rules send every worker to Codex, by task difficulty:

| Task class | Harness | Model | Effort |
| --- | --- | --- | --- |
| Very difficult: architectural, multi-system, or high-risk | `codex` | `gpt-6.2-sol` | `high` |
| Ordinary ship work: bounded feature or known bug | `codex` | `gpt-6.1-terra` | `high` |
| Plan, investigation, review, or audit | `codex` | `gpt-6.1-terra` | `high` |
| Trivial mechanical edit | `codex` | `gpt-6-luna` | `xhigh` |
| No rule fits (default) | `codex` | `gpt-6.1-terra` | `high` |

While `crew-dispatch.json` exists, `fm-spawn.sh` refuses a worker without an explicit harness.
So `crew-harness` applies only when no rule and no default resolves.

A rule's `use` can also list several profiles. Firstmate then ranks the eligible profiles by the `spendPriority` that `quota-axi` reports.
An optional top-level `preferred_provider` names the provider family to spend first.
This example spreads ordinary work over Codex and Grok Build:

```json
{
  "when": "The task is a ship lane of ordinary difficulty.",
  "use": [
    { "harness": "codex", "model": "gpt-6.1-terra", "effort": "high" },
    { "harness": "grok" }
  ]
}
```

The Firstmate clone's `docs/configuration.md` owns the full schema, quota floors, and the optional typed resolver `bin/fm-dispatch-resolve.sh`.

## Override the routing for one task

1. Tell Firstmate which subscription to use in the task message. For example, write "use Grok Build for this task".
2. Firstmate then starts the worker with `--harness grok`. It records the reason with `--dispatch-override "<reason>"` when a stored resolution chose another profile.
3. To move a running worker to another subscription, Firstmate runs `bin/fm-spawn.sh <task-id> --relaunch --harness <name>`. It can add `--model` and `--effort`.

To change the routing for all later tasks, edit `$FM_HOME/config/crew-dispatch.json`.
Firstmate validates the file at session start and reports a `CREW_DISPATCH:` line for an error.
If the change must apply to both Macs, also change `config/firstmate-home/crew-dispatch.json` in this repository through a pull request.

## Work with two Macs

Both Macs use the same subscriptions. A worker on either Mac spends the same Claude, Codex, and Grok windows.
Run `quota-axi` before a large group of workers on either Mac.

- Assign each task to one Mac. Record the owning Mac in the Firstmate backlog. Never run one task on both Macs.
- Each Mac has its own Firstmate home, its own `quota.line`, and its own no-mistakes daemon. Do not restart a daemon that other work uses.
- Run only one Firstmate supervisor in each home.

You can run the two Macs in one of two ways:

1. **Two independent orchestrators.** Each Mac runs `fm` on its own home with Opus 5.5. You give each Mac its own tasks.
2. **One orchestrator with a remote secondmate.** The Studio Firstmate stays the primary. It routes whole tasks to a secondmate home on the other Mac over SSH. The secondmate home inherits `crew-dispatch.json` from the primary. Follow [Two Macs](TWO-MACS.md) for the setup. Do not also run `fm` as a primary on the secondmate home.

Do not copy the Studio's `data/`, `config/`, credentials, or runtime state to the other Mac. Seed the new home from this repository instead.
