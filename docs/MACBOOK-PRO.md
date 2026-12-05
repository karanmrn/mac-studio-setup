# MacBook Pro profile

Start with the [portable Mac setup](../README.md) for Homebrew, the terminal, and FirstMate dependencies. The Pro uses GPT-6.2 Sol as its Codex supervisor and Herdr as its worker backend. The portable installer’s reviewed pins are maintained separately from this machine’s local launcher.

- Start Herdr, then run `fm` from a fresh shell. Start Codex in the FirstMate checkout so its project hooks are available.
- Use Claude Code and Cursor Agent as workers after signing in to their CLIs. OpenCode and OpenRouter can be connected later.
- Keep one global skill library and link it into the agents that use it. FirstMate’s bundled skills live in its checkout.
- Use the Codex footer for the active model, context and allowance windows. Run `quota-axi --tui` in a Herdr split to see provider quota and credit information when available. Claude Code has its own session-cost status line.
- Use T3 Code and Rex as the Studio does. Follow [Rex and T3 Code](REX-T3.md) for sign-in, the Rex server, and the one-task-per-machine rule.
- Keep project clones under `$FM_HOME/projects/` and the project registry under `$FM_HOME/data/`. Configure them locally with authenticated Git access.

See the [Herdr dotfiles guide](https://github.com/karanmrn/karan-herdr-shortcut-setup/blob/main/docs/macbook-pro-firstmate.md) for the Pro’s launcher and project-selection commands.


## MacBook Pro validation checklist

- Run `bin/fm-bootstrap.sh` from the FirstMate checkout to check the core dependencies. Run `gh auth status` from the same terminal that will launch FirstMate, then register the projects you want to use locally.
- Run `herdr integration status` and confirm the workers you use are signed in. Verify with a small dispatch before relying on unattended work.
- Treat the historical Studio Brewfile as a broader inventory. Azure CLI, MemPalace, Skillspector, Prime Agent, and the reviewr plugin are optional for the Pro workflow.
- Use one installation channel per CLI. If Codex is installed standalone, update it with `codex update`. Update the other tools through the manager that installed them. Refresh the bundled Herdr skill when Herdr changes.
