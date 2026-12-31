---
name: ghreap
description: Close the Herdr worktrees and agents of the current repo whose PR is already merged (GitHub, or TanStack Source via src). Use when the user runs /ghreap, or says "close merged worktrees", "clean up merged PRs", "reap finished agents", "remove worktrees for merged PRs".
compatibility: Requires herdr, git, gh (src on TanStack Source), and ~/.zsh_functions from tombeckenham/dotfiles. Run from the repo, inside Herdr.
---

# ghreap

Closes every linked worktree of the current repo whose branch has a merged PR, and stops the agents in its Herdr workspace.

## Invoke

```bash
RUN="${CLAUDE_PLUGIN_ROOT:-$HOME/code/dotfiles/plugins/ghsb}/scripts/run"
zsh "$RUN" ghreap --repo --merged --dry-run
```

1. Run the dry run and show the user the list.
2. If the list is not empty and the user did not already say to go ahead, ask before you continue.
3. Run `zsh "$RUN" ghreap --repo --merged --yes`. Without `--yes` it waits on a `read -q` prompt and hangs.

Do not write your own loop of `herdr worktree remove`. `ghreap` already does these things:

- It skips this workspace and any workspace with a working agent.
- It skips branches with no PR, or with an open PR.
- It keeps the files of a worktree that has uncommitted changes or unpushed commits. It only closes the workspace and its agents.
- It finds the PR with `src` when origin is on source.tanstack.com, and with `gh` otherwise.

Drop `--merged` to include closed-unmerged PRs too. Drop `--repo` to reap agents in every repo.

## After it runs

Print stdout. Say how many were reaped, how many kept their files, and how many failed.
