# dotfiles

macOS dev environment focused on a GitHub-issue → git-worktree → Claude Code workflow.

## Demo

<video src="https://github.com/user-attachments/assets/3798331d-fe6b-4337-835e-aeacddb075d9" controls width="100%"></video>

## Commands

Custom shell functions live in `functions/`. `bootstrap.sh` symlinks the directory to `~/.zsh_functions/`, and `.zshrc` auto-sources every `*.zsh` file inside it. An open shell re-sources that directory before the next command when one of those files changes (`functions/_ghsb_reload.zsh`). A shell that was already open when that hook was added needs one `source ~/.zshrc`.

### `ghsb` — issue + Herdr session + finish review pipeline (Architecture A)

Sandbox-oriented successor to the `ghwt` *session* layer. Ghostty stays your terminal; **Herdr** holds the agent session. Optional **Cloudflare Sandbox** provisions a remote preview/dev env. Wrap-up is push + PR unless you pass `--video` / `--review-fix`.

```sh
ghsb [-c] [-f] [-b <branch>] [-i <N>] [--local|--cf] [--video] [--review-fix] "Issue title"
ghsb finish [--video] [--review-fix] [session-id]
ghsb review <pr-number>          # same as ghsbpr
ghsb status|attach|links|list|rm [session-id]
```

| Piece | Role |
| --- | --- |
| Ghostty | Terminal UI (unchanged) |
| Herdr | Persistent agent panes (cockpit) |
| Local worktree | Herdr worktree at `~/.herdr/worktrees/{repo}/{branch-slug}` |
| Cloudflare Sandbox (`--cf`) | Remote clone + dev server + preview URL |
| `ghsb finish` | Push + PR + ranked files. `--video` / `--review-fix` are opt-in. |

**Finish pipeline** (`ghsb finish`):

1. Push branch and ensure a PR exists  
2. Rank changed files for manual review  
3. `--video`: Playwright walkthrough if UI files changed  
4. `--review-fix`: prompt the same grok/claude/opencode session to review and fix  
5. Print PR, github.dev, dev env, and preview links  

```sh
# Local Herdr session (default wrap-up: push + PR)
ghsb "Add dark mode"

ghi --video --review-fix -i 42   # opt in to recording + self-review

ghsb finish --video --review-fix   # from the worktree, or pass session id
ghsb links
```

Cloudflare Worker lives in `sandbox/` — see `sandbox/README.md`. Session state: `~/.ghsb/sessions/`.

Grok starts with **always-approve**. Claude uses **permission-mode auto**. OpenCode asks before each permission.

Source: `functions/ghsb.zsh`, `functions/_ghsb_common.zsh`, `scripts/ghsb-record-preview.mjs`.

### `ghi` — issue + worktree from the repo root in Herdr

Same checkout as `ghsb` (issue → branch → Herdr worktree → setup). The checkout assigns the issue to you. Run it from the repo root space (e.g. `openstory`). Creates a worktree grouped under that repo, switches you to it, and starts the agent there. Does not rename or `cd` the root space. Does not open Cursor.

```sh
# Inside Herdr, from the repo root space:
ghi [-c] [-f] [-b <branch>] [-i <N>] [--no-agent] [--video] [--review-fix] "Issue title"
ghi review <pr-number>      # same as ghipr
ghi reviews                 # same as ghiprs
ghi branch "Add dark mode"  # same as ghb (no GitHub issue)
```

| Flag | Description |
| --- | --- |
| `-c`, `--current` | Branch from the current branch (default: repo's default branch). |
| `-b <branch>` | Use an existing branch instead of creating one. |
| `-f`, `--fork` | Target the fork's own issue tracker instead of upstream (forks only). |
| `-i <N>` | Develop an existing issue instead of creating a new one. |
| `--no-agent` | Stop after the worktree (no agent). |
| `--video` | After the PR, record a Playwright walkthrough (`ghsb finish --video`). |
| `--review-fix` | After the PR, self-review and fix in this same agent. |

What it does:

1. Requires a Herdr pane (`HERDR_PANE_ID`, usually the repo root space) or the Herdr app.
2. Creates or reuses the issue, branch, and Herdr worktree at `~/.herdr/worktrees/{repo}/{branch-slug}` (grouped under the repo in the sidebar).
3. Runs `_worktree_setup`, labels the worktree `{N}-{slug}`, and focuses that space. The space you ran it from stays as-is.
4. Starts grok/claude/opencode in the worktree pane once that shell is idle.
5. Writes a `ghsb` session. Default agent wrap-up is push + PR only.

Herdr TUI or Herdr app: the terminal you run it from decides. A TUI pane uses the TUI. An app terminal, or any other terminal while the app's window is open, uses the app: the agent starts in a new space for the worktree, or in a new tab if that space is already open. If an agent is live there, it gets the prompt. The app has its own Changes panel (uncommitted work only), so reviewr is not opened; `ghipr` and `sripr` open Annotator there instead. The same goes for `ghb`, `ghipr`, `ghiprs`, `ghis`, `sri` and `tri`. `ghsb`, `ghwtv`, `hsplt` and `ghreap` drive the TUI only.

Source: `functions/ghi.zsh`. Check: `scripts/test_herdr_app.zsh`.

### `ghb` / `ghib` / `ghi branch` — branch + worktree from the repo root in Herdr (no issue)

Same Herdr flow as `ghi` (worktree grouped under the repo, focus that space, start the agent, open reviewr). Does not create a GitHub issue. `ghwtb` is the Cursor sibling.

```sh
ghb "Add dark mode"          # slugs to add-dark-mode
ghb -b my-branch
ghb -c "from current"
ghib "Add dark mode"         # same
ghi branch "Add dark mode"   # same
```

Source: `functions/ghb.zsh`.

### `ghipr` / `ghi review` — PR review in the current Herdr space

Same checkout as `ghsbpr` (PR Herdr worktree + ranked files + review prompt), but the review agent stays in the space you already opened. Does not open Cursor.

```sh
# Inside Herdr, in a new space:
ghipr <pr-number>
ghi review <pr-number>   # same
ghipr --no-agent 42      # checkout + rank files only
ghipr --no-focus 42      # start the review without switching this pane
```

What it does:

1. Requires a Herdr pane (`HERDR_PANE_ID`) or the Herdr app.
2. Checks out the PR into a Herdr worktree at `~/.herdr/worktrees/{repo}/{branch-slug}` (same as `ghsbpr` / `ghwtpr`), including fork PRs via `gh pr checkout`.
3. If the PR is behind its base or GitHub reports conflicts, merges (then rebases if the merge conflicts) the base branch into the worktree for review. Local only — does not push. Real conflicts abort and the review runs against the PR as authored.
4. Ranks changed files, writes a review session, focuses the PR worktree space (repo root stays as-is), and opens herdr-reviewr in a right split. In the Herdr app it opens [Annotator](https://github.com/jakub-tucek/herdr-annotator) there instead, on the whole PR diff against its base.
5. Starts grok/claude/opencode with `/review-pr` (or `/pr-review-toolkit:review-pr`) plus a parallel `/ponytail-review` in the worktree pane once the shell is idle. After both finish, the agent runs `/pr-summarise <pr>` and prints that table last.

Annotator is a Herdr app mod, installed by hand. It needs Rust. Keep the clone, since its updater builds from it:

```sh
git clone https://github.com/jakub-tucek/herdr-annotator.git ~/code/herdr-annotator
python3 ~/code/herdr-annotator/scripts/install.py
```

Click a line to comment, then **Review & send…** sends every comment to the agent in that tab. Its GitHub tab does not cover TanStack Source PRs.

Source: `functions/ghipr.zsh`.

### `ghiprs` — review every assigned PR whose workspace is closed

From the repo root Herdr space. For each open PR assigned to you that is not a draft and whose Herdr workspace is not open, runs `ghipr --no-focus` (worktree + herdr-reviewr + review agent). Starts the lowest PR numbers first, five at a time. This pane stays on the repo root.

```sh
ghiprs            # start the 5 oldest assigned to you
ghiprs --all      # every open PR, not only ones assigned to you
ghiprs --max 10   # start a larger batch
ghiprs --dry-run  # print start/skip only
```

Skip rule: a ghsb session for that PR has a `herdr_workspace` that is still in `herdr workspace list`, or the PR branch's worktree is already open in a live workspace. Otherwise the worktree directory is reopened if it exists. If it does not, one is created, including when the local branch is still around after the old worktree was removed.

Source: `functions/ghiprs.zsh`.

### `ghis` — start every assigned issue that has no PR

From the repo root Herdr space. For each open issue assigned to you that GitHub does not link to a pull request, and whose Herdr workspace is not open, runs `ghi --no-focus -i N`. Starts the lowest issue numbers first, five at a time. This pane stays on the repo root. Issues with an empty body are listed and skipped.

```sh
ghis              # start the 5 oldest assigned to you
ghis --all        # every open issue, not only ones assigned to you
ghis --max 10     # start a larger batch
ghis --dry-run    # print start/skip only
ghi issues        # same
```

Source: `functions/ghis.zsh`. Check: `scripts/test_ghis.zsh`.

### `sri` — same commands on TanStack Source

`sri`, `sris`, `srb`, `sripr`, and `sriprs` are the `src` equivalents of `ghi`, `ghis`, `ghb`, `ghipr`, and `ghiprs`. Same flags and Herdr flow. Issue and pull request calls go through the `src` CLI (`source.tanstack.com`) instead of `gh`. `sri review`, `sri reviews`, `sri issues`, and `sri branch` dispatch the same way `ghi` does.

```sh
sri -i 42
sri issues --all
sri review 99
srb "Add dark mode"
```

Source: `functions/sri.zsh`.

### `tri` / `tris` — Trello card + worktree from the repo root in Herdr

Same Herdr checkout as `ghi` (card → branch → worktree → agent), with a Trello card instead of a GitHub issue. A pasted card URL is the branch name: `/c/SHORT/196-slug` becomes `SHORT-slug`. `tri` does not read the card. The agent in the worktree does. Before coding, that agent moves the card to the list named In Progress. It moves the card to Done only after the PR is merged.

```sh
tri config --list <list-ari> [--board <board-url>]
# In Grok: /tri https://trello.com/c/4QHZ15LN/196-slug
# In Grok: /tri 196
tri branch "Add dark mode"   # same as ghb (no card)
```

`tris` starts cards assigned to you on the configured inbox list, lowest card number first, five at a time. It skips an open Herdr workspace and an empty description. There is no Trello version of `ghipr`; pull request review stays on GitHub.

The agent does not start until the card description is non-empty. Sign in once in Grok: `/mcps`, select `trello`, press `i`.

Source: `functions/tri.zsh`, `functions/tris.zsh`, `functions/_tri_common.zsh`. Check: `scripts/test_tri.zsh`.

### `ghsbpr` / `ghsb review` — PR review in Herdr

Architecture A sibling of `ghwtpr`: checkout a PR, rank files for manual review, launch pr-review in **Herdr**, print links.

```sh
ghsbpr <pr-number>
ghsb review <pr-number>   # same
```

Source: `functions/ghsbpr.zsh`.

### `ghwt` — GitHub issue + worktree + Claude

Classic workflow. One command turns an idea into a checked-out worktree with an agent in tmux (or the current terminal).

```sh
ghwt [-c] [-f] [-b <branch>] [-i <number>] "Issue title"
```

| Flag | Description |
| --- | --- |
| `-c`, `--current` | Branch from the current branch (default: repo's default branch). |
| `-b <branch>` | Use an existing branch instead of creating one. |
| `-f`, `--fork` | Target the fork's own issue tracker instead of upstream (forks only). |
| `-i <number>` | Develop an existing issue instead of creating a new one. |

What it does:

1. Detects whether you're in a fork (compares `origin` URL with what `gh` resolves) and routes issue creation to the upstream repo if so. Pass `-f`/`--fork` to instead create/reuse issues on the fork itself; `-i <N>` then resolves against whichever target is in effect.
2. Fetches all remote refs.
3. Creates the issue (or reuses `-i <N>`) and creates the branch — via `gh issue develop` for direct repos, or manually for forks.
4. Creates a Herdr worktree at `~/.herdr/worktrees/{repo}/{branch-slug}` (grouped under the repo in the Herdr sidebar). Existing `~/.claude/worktrees/{repo}-{N}` checkouts are reused and opened as Herdr worktrees.
5. Runs `_worktree_setup` — executes `."setup-worktree"[]` from `.cursor/worktrees.json` if present, otherwise copies `.env.local`, `.dev.vars`, and `local.db` if they exist.
6. Calls `splt` (opens Cursor at the worktree, tiles left, shows the PICK ME banner), then launches `claude --permission-mode plan "Implement GitHub issue #N..."` in a new tmux window if `$TMUX` is set, otherwise in the current terminal.

Source: `functions/ghwt.zsh`.

### `ghwtv` — GitHub issue + worktree + agent in Herdr

Same issue → branch → worktree as `ghwt`, with grok/claude/opencode in Herdr. Does **not** open Cursor or terminal-code (tode). Pass `--tode` for the old split.

```sh
ghwtv [-c] [-f] [-b <branch>] [-i <number>] [--tode] [--video] [--review-fix] "Issue title"
ghwtv -e <number>
```

Detection: `HERDR_ENV=1` plus `HERDR_PANE_ID` means you are already inside Herdr.

| Where you run it | What happens |
| --- | --- |
| Inside Herdr | Starts grok/claude/opencode in this pane once the shell is idle. `--tode` also splits and opens terminal-code. |
| Outside Herdr | Uses the worktree workspace, same agent, prints `herdr` so you can attach. |

Source: `functions/ghwtv.zsh`.

### `ghwtprv` — GitHub PR review + herdr-reviewr in Herdr

Same PR checkout as `ghwtpr` (fork-aware `gh pr checkout` into a Herdr worktree), but opens **[herdr-reviewr](https://github.com/persiyanov/herdr-reviewr)** in a Herdr split instead of Cursor.

```sh
ghwtprv [-i] <pr-number>
```

Detection: `HERDR_ENV=1` plus `HERDR_PANE_ID` means you are already inside Herdr.

| Where you run it | What happens |
| --- | --- |
| Inside Herdr | Opens reviewr in a right split on this pane (cwd = PR worktree), starts grok/claude/opencode with `/review-pr` in this pane once the shell is idle. |
| Outside Herdr | Creates a Herdr workspace at the worktree, same split + agent, prints `herdr` so you can attach. |

Needs the plugin once: `herdr plugin install persiyanov/herdr-reviewr`.

In reviewr: `u`/`b`/`t` switch uncommitted / branch / last-turn; `3` is the PR tab; `s` sends line comments to the agent.

Source: `functions/ghwtprv.zsh`.

### `ghwtrm` — remove a `ghwt` worktree

```sh
ghwtrm [<issue-number>]
```

Removes the Herdr worktree (`herdr worktree remove`) for that issue. With no argument it targets the current linked worktree, so you can just run `ghwtrm` from inside the checkout you want to clean up. Legacy `~/.claude/worktrees/{repo}-{N}` paths still resolve.

Source: `functions/ghwtrm.zsh`.

### `ghreap` — stop finished agents

```sh
ghreap [-n|--dry-run] [-y|--yes]
```

`ghi` / `ghipr` / `ghwt` start an agent per ticket and nothing ever stopped them, so finished work kept an agent (and its worktree) resident. `ghreap` walks `herdr agent list`, and for each agent sitting in a linked worktree whose branch has a **merged or closed** PR:

- clean and pushed → `herdr worktree remove` (agent stops, worktree deleted)
- uncommitted changes or unpushed commits → `herdr workspace close` (agent stops, **files kept**)

Never touches the current pane, an agent that is still working, or a branch with no PR yet. Prints the plan and asks before doing anything; `-n` just lists.

Source: `functions/ghreap.zsh`. Check: `scripts/test_ghreap.zsh`.

### `ghscan` — scan an untrusted GitHub repo

```sh
ghscan [--agent claude|opencode] [--no-agent] [--allow-host HOST] <owner/repo|url> [<pr>]
```

Clones into `~/sandboxes/ghscan/` with `--no-checkout`, so the repo's hooks and symlinks never land on the host. The scan reads Git objects only. A symlink, submodule, opaque binary, `curl | sh`, encoded PowerShell, reverse shell, `pull_request_target`, or an install script that touches the network is a blocking finding. A `.bat`, `.cmd`, or `.ps1` file is blocking only when its contents download or execute a remote command. A local `npm` or `pip` install, or a URL printed in an echo, is a note.

By default those findings do not stop the command. `ghscan` checks the repo out inside a new `sbx` sandbox (`--skills off`) and starts `claude` to review them. Pass `--agent opencode` for OpenCode, or `--no-agent` for a scan only (exit 2 on a blocking finding, no sandbox). The agent starts only when `sbx policy check network https://example.com` is denied, which is what `sbx policy init deny-all` sets up. The model host is allowed only for that sandbox. Claude defaults to `api.anthropic.com`. OpenCode needs `--allow-host`.

Source: `functions/ghscan.zsh`. Check: `scripts/test_ghscan.zsh`.

### `ghwtb` — branch + worktree (no issue)

```sh
ghwtb [-c] [-b <branch>] [<branch-name-or-description>]
```

Same worktree + Cursor + Claude/Grok flow as `ghwt`, but skips GitHub issue creation. Creates a new branch (or reuses an existing one), checks it out as a Herdr worktree at `~/.herdr/worktrees/{repo}/{branch-slug}`, and launches the AI agent. Pass a description with spaces to auto-slugify the branch name (e.g. `"Add dark mode"` → `add-dark-mode`). Inside Herdr, use `ghb` / `ghi branch` instead.

| Flag | Description |
| --- | --- |
| `-c`, `--current` | Branch from the current branch (default: repo's default branch). |
| `-b <branch>` | Use an explicit branch name; any remaining text is passed to the AI as context. |

Source: `functions/ghwtb.zsh`.

### `wt` — generic worktree for an existing branch

```sh
wt <branch-name>
```

Same worktree + Cursor + Claude flow as `ghwt`, but for a branch that isn't tied to a GitHub issue. Fetches the branch from `origin` if it isn't local, sanitises slashes and other shell-unfriendly characters, and creates a Herdr worktree at `~/.herdr/worktrees/{repo}/{branch-slug}`.

Source: `functions/wt.zsh`.

### `ght` — open a Ghostty window in the current directory

```sh
ght [command...]
```

Opens a new Ghostty window in `$PWD`. If a command is supplied, it runs it after opening. Reuses a running Ghostty instance via osascript instead of launching a second app.

Source: `functions/ght.zsh`.

### `hsplt` — attach a running Herdr workspace + split Cursor

Opens an **existing** Herdr workspace for an issue or PR. Default: a **new Ghostty window** (PICK ME banner, Cursor left, `herdr agent attach` for that space). Two windows can show different spaces. `--here` uses this terminal instead. Does not create a worktree or start an agent.

```sh
hsplt 1220                      # new Ghostty window
hsplt --here pr 1178            # this terminal
hsplt --remote workbox 1220
hsplt --remote workbox --session agents pr 46
hsplt                           # workspace for the current directory
```

| Flag | Description |
| --- | --- |
| `-n`, `--new-window` | New Ghostty window (default). |
| `--here` | PICK ME + attach in this terminal. |
| `-r`, `--remote HOST` | `herdr --remote HOST` (SSH config Host or `user@host`). Workspace lookup runs over SSH. |
| `-s`, `--session NAME` | Named Herdr session (`HERDR_SESSION` / `herdr --session`). |
| `--pr` | Treat the number as a PR (`hsplt pr 1178` is the same). |

Matching (live Herdr workspaces only): `{N}-{slug}`, `{repo}-{N}`, `pr-{N}-{branch-slug}` (or old `pr-{N}`), `{repo}-pr-{N}`, or an exact label. A bare number tries the issue first, then the PR. Pass `--remote` when the Herdr server is on another machine.

Source: `functions/hsplt.zsh`.

### `splt` — "PICK ME" attention banner

```sh
splt
```

Big yellow ASCII banner used by `ghwt` so it's obvious which terminal to look at while Cursor opens. Opens Cursor at the current directory (or a path you pass), then tiles that window to the left half of the screen. Press Enter to dismiss.

Source: `functions/splt.zsh`.

### Internal helpers

`functions/_worktree_setup.zsh` and `functions/_cursor_tile_left.zsh` are sourced by the commands above and aren't meant to be called directly.

## Installation

```sh
git clone https://github.com/tombeckenham/dotfiles.git ~/dotfiles
cd ~/dotfiles
./bootstrap.sh
```

Open a new terminal afterwards so the shell config loads.

Prerequisites: macOS, your admin password (the script calls `sudo pmset`), and a browser for the GitHub OAuth login that runs partway through.

`bootstrap.sh` is idempotent — re-run it any time you pull new changes.

## What `bootstrap.sh` does

1. Installs Xcode Command Line Tools and Homebrew if either is missing.
2. Runs `brew bundle` against `Brewfile`. Homebrew is only used where the project has no macOS installer: GnuPG and pinentry-mac.
3. Installs the rest from each project's own installer. Curl scripts: [Starship](https://starship.rs), [fnm](https://fnm.vercel.app/install) (`--force-install`, so it does not fall back to Homebrew), [pnpm](https://get.pnpm.io/install.sh), [pyenv](https://pyenv.run), [zoxide](https://github.com/ajeetdsouza/zoxide), [Doppler](https://cli.doppler.com/install.sh), [Herdr](https://herdr.dev/install.sh). GitHub release binaries: `gh`, Git LFS, jq, lefthook, into `~/.local/bin`. Disk images: Ghostty, Grok Build (formerly Cursor), and OrbStack into `/Applications`.
4. Clones [Antidote](https://github.com/mattmc3/antidote) (zsh plugin manager) into `~/.antidote`.
5. Symlinks `.zshrc`, `.zsh_plugins.txt`, `starship.toml`, `herdr/config.toml`, `gpg.conf`, `gpg-agent.conf` and `functions/` into `$HOME` (and `~/.config`, `~/.config/herdr`, `~/.gnupg`). After the reviewr plugin is installed, symlinks `herdr/persiyanov.reviewr/config.toml` to the plugin config path.
6. Authenticates `gh` with the `user` and `write:gpg_key` scopes (refreshes the token if those scopes aren't already granted).
7. Configures git globally: LFS filters, `commit.gpgsign=true`, `tag.gpgSign=true`, and `gh auth setup-git` for HTTPS token auth.
8. If git identity isn't set, prompts for name/email (auto-detected from existing config and the GitHub API), offers to generate an Ed25519 GPG signing key, and registers the key with GitHub via `gh gpg-key add`.
9. Installs the latest Node via `fnm`, Python 3.12 via `pyenv`, and Bun via the official installer.
10. `bun install -g vercel wrangler`, then installs the Claude Code, OpenCode, and Grok Build CLIs.
11. Installs the `persiyanov/herdr-reviewr` Herdr plugin, then the `ghsb` plugin for Claude Code and Grok from this repo's marketplace.
12. Logs in to Doppler and caches the `dotfiles` project's secrets (e.g. `TYPESAFE_API_KEY`). `.zshrc` exports them from Doppler's encrypted local cache on shell start.
13. `pmset` for always-on server mode (`sleep 0`, `displaysleep 5`, `autorestart 1`).
14. `lefthook install` — wires up the pre-commit secret scanner from `lefthook.yml`.

## Shell config

- **`.zshrc`** — loads Antidote plugins, sets up the Starship prompt, initialises zoxide (`z`, `zi`), adds Bun / pnpm / fnm to `PATH`, puts pyenv shims on `PATH` at startup, and auto-sources every `*.zsh` file in `~/.zsh_functions/`. Open shells re-source that directory before the next command when a function file changes.
- **`.zsh_plugins.txt`** — `zsh-autosuggestions`, `zsh-syntax-highlighting`, `zsh-completions`, `zsh-history-substring-search`, plus the `git`, `node`, `npm` and `macos` ohmyzsh plugin paths.
- **`starship.toml`** — fast prompt: directory (truncated to repo root), git branch and status, command duration if it took longer than 2s. Language modules are disabled to keep prompt rendering quick.
- **`herdr/config.toml`** — Herdr config, symlinked to `~/.config/herdr/config.toml`. Turns off onboarding, enables kitty graphics, sorts the agent panel by spaces, and binds cmd+t to a new tab and cmd+r to toggle reviewr.
- **`herdr/persiyanov.reviewr/config.toml`** — reviewr settings, symlinked to `~/.config/herdr/plugins/config/persiyanov.reviewr/config.toml`.
- **`gpg.conf` / `gpg-agent.conf`** — `auto-key-retrieve`, `pinentry-mac`, 10-minute default cache (2-hour max).
- **`lefthook.yml`** — pre-commit hook that greps staged files for private keys, OpenAI keys (`sk-…`), GitHub tokens (`ghp_…`) and PEM headers, and blocks the commit if any are found.

## File layout

```
.
├── bootstrap.sh           # Installer (run once, safe to re-run)
├── Brewfile               # Homebrew: gnupg, pinentry-mac
├── .zshrc                 # Shell config
├── .zsh_plugins.txt       # Antidote plugin list
├── starship.toml          # Prompt
├── herdr/
│   └── config.toml        # Herdr config → ~/.config/herdr/config.toml
├── gpg.conf               # GPG settings
├── gpg-agent.conf         # GPG agent
├── lefthook.yml           # Pre-commit hooks
├── scripts/
│   └── ghsb-record-preview.mjs   # Playwright PR preview video
├── sandbox/               # Cloudflare Sandbox Worker for ghsb --cf
└── functions/             # Custom zsh commands
    ├── ghsb.zsh
    ├── ghsbpr.zsh
    ├── ghi.zsh
    ├── ghb.zsh
    ├── ghipr.zsh
    ├── ghiprs.zsh
    ├── ghis.zsh
    ├── tri.zsh
    ├── tris.zsh
    ├── _tri_common.zsh
    ├── _ghsb_common.zsh
    ├── ghwt.zsh
    ├── ghwtv.zsh
    ├── ghwtprv.zsh
    ├── ghwtb.zsh
    ├── ghwtpr.zsh
    ├── ghwtrm.zsh
    ├── wt.zsh
    ├── ght.zsh
    ├── hsplt.zsh
    ├── splt.zsh
    ├── _worktree_setup.zsh
    └── _cursor_tile_left.zsh
```

## Agent skills (marketplace)

### `ghagents` — turn agents on/off

Every launcher picks the agent with `_ghsb_pick_ai` (ticket number mod pool size). `ghagents` sets which agents are in that pool, persisted to `~/.ghsb/agents`:

```bash
ghagents                      # show the current pool
ghagents claude               # out of Grok credits — send everything to Claude
ghagents grok claude opencode # back to the default three-way split
```

Known agents: `grok`, `claude`, `opencode`. `GHSB_AGENTS="claude"` overrides the file for one shell or one command.

OpenCode differs from the other two in `functions/_ghsb_common.zsh`: it starts with no extra flags, so the TUI asks before each permission, and `_ghsb_review_cmd` hands it the review task in plain English. Grok starts with `--always-approve`. Claude gets `--permission-mode auto`. Both still get their review slash commands.

This repo is a Grok / Claude Code marketplace. The `ghsb` plugin exposes `/ghi`, `/ghb`, `/ghipr`, `/ghiprs`, `/ghis`, `/tri`, `/tris`, `/ghwtb`, and `/wtsetup` so an agent can call those functions (they live in `~/.zsh_functions` via `bootstrap.sh`; a non-interactive shell will not have them unless it uses the plugin runner). `/tri` and `/tris` read Trello with the Trello MCP, then the shell creates the worktree.

A fork PR worktree (`ghipr`, `ghiprs`, `sriprs`, …) starts with nothing installed and no env files. The review agent reviews by reading, runs nothing from the PR, and asks you at the end of its summary whether to run the full setup. You run that with `wtsetup` in the worktree, or `/wtsetup` in the agent. The agent cannot start that skill itself.

```sh
# Grok
grok plugin marketplace add tombeckenham/dotfiles
grok plugin install ghsb --trust

# Claude Code
claude plugin marketplace add tombeckenham/dotfiles
claude plugin install ghsb@dotfiles
```

Local checkout instead of GitHub:

```sh
grok plugin marketplace add ~/code/dotfiles
```

`/ghiprs` starts review agents for open PRs assigned to you whose Herdr workspace is closed, lowest number first, five at a time, without leaving the current pane. `/ghiprs --all` drops the assignee filter. `/ghis` does the same for open issues assigned to you that have no linked pull request and a non-empty body. `/ghis --all` drops the assignee filter.

## Caveats / forking notes

- macOS only — uses `xcode-select`, `pmset`, `osascript`, and `pinentry-mac` at `/opt/homebrew/bin/pinentry-mac`. `/opt/homebrew/bin` stays on `PATH` for GnuPG and pinentry-mac.
- `bootstrap.sh` calls `sudo pmset` to keep the machine awake. Remove that block if you don't want always-on power management.
- `ghwt`, `ghwtv`, `ghwtprv`, `ghwtb`, and `wt` assume Claude Code is installed and on `PATH` (`bootstrap.sh` installs it). New worktrees are Herdr worktrees under `~/.herdr/worktrees/{repo}/{branch-slug}` (legacy `~/.claude/worktrees/{repo}-{N}` checkouts are still opened). `ghwtv --tode` needs `tode` and `herdr` on `PATH`. `ghwtprv` needs `herdr` and the `persiyanov.reviewr` plugin (`herdr plugin install persiyanov/herdr-reviewr`).
- If you fork this repo, prune `Brewfile` and skip the installer steps in `bootstrap.sh` you don't want (Vercel, Wrangler, OpenCode, Grok, GPG key generation, etc.).
