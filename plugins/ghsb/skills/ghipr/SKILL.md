---
name: ghipr
description: Review one GitHub PR in Herdr, or one TanStack Source PR with sripr (worktree, herdr-reviewr or Annotator in the Herdr app, review agent). Use when the user wants to review a PR, run /ghipr, or says "ghipr 123", "review PR N", "ghi review".
compatibility: Requires a Herdr pane (HERDR_PANE_ID) or the Herdr app (herdr-app), gh (src on TanStack Source), git, and ~/.zsh_functions from tombeckenham/dotfiles.
---

# ghipr

Run `ghipr` from this Herdr pane. Same as `ghi review <n>`.

## Invoke

```bash
RUN="${CLAUDE_PLUGIN_ROOT:-$HOME/code/dotfiles/plugins/ghsb}/scripts/run"
zsh "$RUN" ghipr [flags] <pr-number>
```

If `HERDR_PANE_ID` is unset and `herdr-app ls` fails, stop and tell the user to open the Herdr app or run this from a Herdr pane (repo root space).

Need the PR number. If missing, `gh pr list` and ask, or use `ghiprs` when they want every assigned PR.

`ghipr --help` for flags.

Checkout updates the worktree from the PR's base (merge, then rebase) when the PR is behind or GitHub reports conflicts. Local only — not pushed. The review agent runs `/ponytail-review` in parallel with `/review-pr`. After both finish, it runs `/pr-summarise <pr>` and prints that table last.

| User intent | Command |
| --- | --- |
| Review PR 99 | `ghipr 99` |
| Checkout only | `ghipr --no-agent 99` |
| Start without switching this pane | `ghipr --no-focus 99` |

## After it runs

Print stdout. Do not start a second review agent in this pane. Several PRs → `ghiprs`, not a loop of `ghipr` (that would steal focus).

## TanStack Source

When `src repo view --json nameWithOwner` prints the repo, it is on TanStack Source, not GitHub. Run `sripr` in place of `ghipr`, with the same flags: `zsh "$RUN" sripr [flags] <pr-number>`. Use `src pr list` to find the number, and `sriprs` for several PRs.
