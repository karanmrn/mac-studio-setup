# MacBook Pro profile

Start with the [portable Mac setup](../README.md) for Homebrew, the terminal, and FirstMate dependencies. The Pro uses GPT-6.2 Sol as its Codex supervisor and Herdr as its worker backend. The portable installer’s reviewed pins are maintained separately from this machine’s local launcher.

- Start Herdr, then run `fm` from a fresh shell. Start Codex in the FirstMate checkout so its project hooks are available.
- Use Claude Code and Cursor Agent as workers after signing in to their CLIs. OpenCode and OpenRouter can be connected later.
- Keep one global skill library and link it into the agents that use it. FirstMate’s bundled skills live in its checkout.
- Use the Codex footer for the active model, context and allowance windows. Run `quota-axi --tui` in a Herdr split to see provider quota and credit information when available. Claude Code has its own session-cost status line.
- Keep project clones under `$FM_HOME/projects/` and the project registry under `$FM_HOME/data/`. Configure them locally with authenticated Git access.

See the [Herdr dotfiles guide](https://github.com/karanmrn/karan-herdr-shortcut-setup/blob/main/docs/macbook-pro-firstmate.md) for the Pro’s launcher and project-selection commands.
