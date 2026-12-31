---
name: ghb
description: Start branch work in Herdr without filing a GitHub issue (srb on TanStack Source). Use when the user wants a branch-only worktree, run /ghb or /ghib or /ghi branch, or says "just a branch", "no issue", "ghb", "ghib", "start a branch for X".
compatibility: Requires a Herdr pane (HERDR_PANE_ID) or the Herdr app (herdr-app), gh (src on TanStack Source), git, and ~/.zsh_functions from tombeckenham/dotfiles.
---

# ghb

In-Herdr branch work. No GitHub issue. Same as `ghib` and `ghi branch`.

Do not use `ghwtb` from a Herdr pane (`ghwtb` is the Cursor path). Do not invent a parallel git/gh flow.

## Invoke

```bash
RUN="${CLAUDE_PLUGIN_ROOT:-$HOME/code/dotfiles/plugins/ghsb}/scripts/run"
zsh "$RUN" ghb [flags] <branch-name-or-description>
```

If `HERDR_PANE_ID` is unset and `herdr-app ls` fails, stop and tell the user to open the Herdr app or run this from a Herdr pane (repo root space).

`ghb --help` for flags. Do not pass `--help` unless the user asked.

| User intent | Command |
| --- | --- |
| Slug from a description | `ghb "Add dark mode"` → branch `add-dark-mode` |
| Exact branch name | `ghb -b my-branch` |
| Branch from current | `ghb -c "description"` |
| Worktree only | `ghb --no-agent "description"` |

There is no issue-body wait (there is no issue). After it runs, print stdout. Do not `cd` this pane; `ghb` focuses the worktree space itself.

## TanStack Source

When `src repo view --json nameWithOwner` prints the repo, it is on TanStack Source, not GitHub. Run `srb` in place of `ghb`, with the same flags: `zsh "$RUN" srb [flags] <branch-name-or-description>`. The agent then opens its pull request with `src`, not `gh`.
