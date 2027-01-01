# Mac Studio and MacBook Pro setup

This repository installs the portable Codex and Herdr workflow on Apple Silicon macOS.
The portable Codex config uses GPT-6.2 Sol with high reasoning where the account supports it.
Firstmate remains the supervisor. Each worker uses an isolated worktree and its own delivery contract.

For Mac Pro setup and manual service steps, see the [Mac Pro checklist](docs/MAC-PRO.md).

## Fresh Claude session on a new Mac

Ask Claude Code to read this section and guide the MacBook Pro setup. The human must complete each login.
For concurrent work on both machines, follow [Two Macs](docs/TWO-MACS.md).

1. Install Homebrew from [brew.sh](https://brew.sh). Install GitHub CLI with `brew install gh`.
2. Run `gh auth login` and `gh auth setup-git`. Use an account with access to Firstmate.
3. Clone this repository and check out the reviewed commit. Open Claude Code in that checkout after installation.
4. Run `bash install.sh --dry-run`. Review the plan. Run `bash install.sh`.
5. Run `codex login` and `claude auth login`. Complete both logins yourself.
6. Run `bash verify.sh`. Resolve any reported differences before continuing.
   Sign in to T3 Code and open Rex once. See [Rex and T3 Code](docs/REX-T3.md).
7. Set up Firstmate on Claude Opus 5.5 with [Opus orchestrator](docs/OPUS-ORCHESTRATOR.md).
   Then provision the MacBook as a separate remote secondmate home using [Two Macs](docs/TWO-MACS.md).
8. Copy and read the private handover folder as described in that guide.

The installer preserves existing files by default. Review differences before using `--replace-config`.
That option backs up replaced files. It does not write through linked parent directories.

The installed WezTerm and Herdr configs reproduce the Studio colours, fonts, spacing, and shortcuts.
Install the pinned Reviewr plugin separately with `herdr plugin install --ref aede1794248fbfc3fc8f45ff77977a718aadbef0 persiyanov/herdr-reviewr`.
Install the pinned model display plugin and link the local launch model plugin separately:

```bash
herdr plugin install --ref 48a4b9490f71d2d818db145564ca6c31fc2805fa pdalinis/herdr-disp-model
herdr plugin action invoke dev.pdalinis.model-display.setup-codex
herdr plugin action invoke dev.pdalinis.model-display.setup-claude
herdr plugin link ~/.config/herdr/plugins-local/launch-model
```

Review the plugins before installing them. The plugin inventory does not include runtime state.
The Starship config is installed, but shell startup files are not changed. Add `eval "$(starship init zsh)"` to your zsh configuration after review.
Source `~/.config/mac-studio-setup/fleet-env.zsh` in your shell after review.

The Claude settings file is an example at `~/.claude/settings.json.example`.
Merge its reviewed settings into `~/.claude/settings.json` without overwriting existing credentials or hooks.
The Codex config omits Studio project paths, trust records, server credentials, and machine-specific plugins.
The status line omits the Studio's raw input capture to avoid saving private session data.
Review [the installed skills inventory](docs/INSTALLED-SKILLS.md). Transfer custom skills privately when needed.
The source inventory does not prove that every skill can be restored automatically.

No screenshot is included. The available Studio screen contained private conversations and project details.
The checked-in configs provide the visual reference until a safely redacted screenshot is available.

Start with the [agent handover](docs/AGENT-HANDOVER.md) for the accepted install command, instruction reading order, and complete workflow contracts.

## Install from this repository

Authenticate once with an account that can read this repository and `karanmrn/firstmate`.
Install Homebrew through [the official Homebrew instructions](https://brew.sh) first.

1. Install GitHub CLI.

   ```bash
   brew install gh
   ```

2. Authenticate GitHub and configure its credential helper.

   ```bash
   gh auth login
   gh auth setup-git
   ```

3. Fetch the bootstrap at a reviewed commit.
   Replace `SOURCE_SHA` with the full source commit from the PR or the merged source.

   ```bash
   SOURCE_SHA=REVIEWED_40_CHARACTER_COMMIT
   gh api "repos/karanmrn/mac-studio-setup/contents/bootstrap.sh?ref=$SOURCE_SHA" \
     --header 'Accept: application/vnd.github.raw+json' > /tmp/mac-setup-bootstrap.sh
   bash /tmp/mac-setup-bootstrap.sh --ref "$SOURCE_SHA" --dry-run
   bash /tmp/mac-setup-bootstrap.sh --ref "$SOURCE_SHA"
   ```

4. Read the [workflow guide](docs/HOW-WE-WORK.md) for login, hook review, startup, and project registration.

The authenticated GitHub command replaces an anonymous curl command for private source.
The bootstrap verifies the Git checkout against the supplied commit.
No token appears in a clone URL or copied config.
Firstmate owns merge and publication of the stable install command.

You can also clone this repository, check out the reviewed commit, and run `bash install.sh`.
The bootstrap keeps each setup revision under `~/.local/share/mac-studio-setup/<commit>`.

## Repeat and upgrade

```bash
bash install.sh --dry-run
bash install.sh --config-only
bash install.sh --upgrade
bash install.sh --replace-config --dry-run
bash install.sh --replace-config
bash verify.sh
```

`--config-only` installs templates without packages or a Firstmate clone.
It supports isolated fixtures. It does not establish a complete working installation.
Existing configs remain intact unless you request `--replace-config`.
Each replacement has a timestamped backup under `~/.local/state/mac-studio-setup/backups`.
Linked parent directories cause a refusal. The installer never writes through another config owner's symlink.

`--upgrade` repeats the reviewed package pins. It does not run broad package updates or restart services.
Use a newer reviewed setup commit to change those pins.
An existing Firstmate clone at another revision requires its own update procedure.

`scripts/update-all.sh` runs the broad daily fleet update, including the kstack daily sync. Use `--dry-run` to preview its categories.
Use `scripts/update-all.sh --pinned` for the reviewed package pins instead.
See [Updating](docs/UPDATING.md) for the log and operational precautions.

## Portable core and optional services

The core installs Codex, Herdr, Treehouse, WezTerm, fonts, and the Firstmate command dependencies.
It also installs Rex, T3 Code (Nightly), and the `t3` CLI. It skips an app that is already in `/Applications`.
The pinned `t3` archive has a SHA-256 check. After that, `t3 update` keeps the CLI current.
Node, Python, jq, and ripgrep use Homebrew's checked packages.
Codex and AXI packages use explicit npm versions and registry integrity verification.
Herdr and Treehouse use versioned release assets with pinned SHA-256 checksums.

The core requires GitHub access and a supported Codex login.
Other model providers, paid research services, runners, databases, and device rigs are optional.
The core does not install global skills packs, copy credentials, activate hooks, or start a daemon.
Use `--with-pipeline` to install the pinned no-mistakes binary when a project requires native pipeline delivery.
That option does not initialize a project or start the shared daemon.

The historical Studio bundle remains available through `bash install.sh --studio`.
It includes broad tools, project clones, and skill packs. Review it before use.
Its old dry-run and verification behavior do not carry the portable profile's guarantees.
The bundle pins SkillSpector. Run `skillspector scan <skill-folder> --no-llm` before you install or update a skill from another author.

## Documentation

| Guide | Contents |
| --- | --- |
| [Two Macs](docs/TWO-MACS.md) | MacBook setup, remote secondmate, and task ownership |
| [Agent handover](docs/AGENT-HANDOVER.md) | Accepted bootstrap, instruction owners, fresh-agent prompt, proof limits |
| [Workflow](docs/HOW-WE-WORK.md) | Codex startup, workers, inboxes, validation, delivery, supervision |
| [Herdr](docs/HERDR.md) | Terminal presentation, keys, lifecycle isolation, reconnect |
| [Migration](docs/MIGRATION.md) | MacBook Air login and capacity checklist |
| [Firstmate](docs/FIRSTMATE.md) | Supervisor and worker boundaries |
| [Orchestration](docs/ORCHESTRATION.md) | Brief, spawn, status, guarded merge owners |
| [Provenance](docs/PORTABLE-PROVENANCE.md) | Source revisions, allowlisted fields, portable substitutions |
| [Validation](docs/PORTABLE-VALIDATION.md) | Reproduction, isolated tests, proof limits |
| [Skills](docs/PORTABLE-SKILLS.md) | Source metadata and custom skill preservation |
| [Updating](docs/UPDATING.md) | Daily fleet and reviewed-pin updates |
| [Rex and T3 Code](docs/REX-T3.md) | Rex server, T3 Code install, updates, and use on both Macs |
| [Opus orchestrator](docs/OPUS-ORCHESTRATOR.md) | Firstmate on Claude Opus 5.5, sign-in, quotas, worker routing, status line |

The older inventory, subscriptions, secrets, panels, and `sol6.md` files are historical Studio references.
They do not define the portable install requirements.

## Optional PubMax runner

`scripts/install-runners.sh` starts one ephemeral Linux runner in the dedicated `pubmax-ci` Colima profile.
It requires the existing `pubmax-actions-runner:ubuntu24-x64` image and GitHub repository administration access.
The profile uses a 30 GiB Docker disk, an 8 GiB root disk, and no host mounts.
The runner uses the `pubmax-linux` label. Docker removes its container and workspace after each job.

The supervisor checks the Mac data volume before starting a container. It refuses to start below 40 GB free.
A runner that is already online can still accept a job if free space falls below 40 GB afterwards.
Monitor host free space during jobs. The guard does not limit growth during a job.
The service does not start Colima after a reboot. Start the profile before relying on the runner.
The repository variable `PUBMAX_SELF_HOSTED` controls merge-group routing and is not changed by the installer.

## License

This repository's own code and documentation are licensed under the [MIT License](LICENSE).
Third-party parts keep their own licences, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
