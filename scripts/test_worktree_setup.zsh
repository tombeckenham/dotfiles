#!/usr/bin/env zsh
# Self-check for _worktree_setup: a worktree marked ghsb-untrusted gets an
# install without scripts and nothing else, until `full` is passed.
source "${0:A:h}/../functions/_worktree_setup.zsh"

fail() { echo "FAIL $1"; exit 1 }

T=$(mktemp -d)
mkdir -p "$T/bin"
print '#!/bin/sh\necho "pnpm $*"' > "$T/bin/pnpm"
chmod +x "$T/bin/pnpm"
PATH="$T/bin:$PATH"

git init -q "$T/repo"
cd "$T/repo"
print '{}' > package.json
touch pnpm-lock.yaml
git add . && git -c user.name=t -c user.email=t@t commit -qm init
print 'SECRET=1' > .env.local
git worktree add -q "$T/wt" -b pr

# Trusted worktree: env copied, plain install
out=$(_worktree_setup "$T/wt")
[[ "$out" == *"pnpm install"* && "$out" != *ignore-scripts* ]] || fail trusted-install
[[ -f "$T/wt/.env.local" ]] || fail trusted-env
rm "$T/wt/.env.local"

# Marked untrusted: install without scripts, no env copy, no repo commands
touch "$(git -C "$T/wt" rev-parse --absolute-git-dir)/ghsb-untrusted"
mkdir .cursor
print '{"setup-worktree":["touch RAN"]}' > .cursor/worktrees.json
out=$(_worktree_setup "$T/wt")
[[ "$out" == *"pnpm install --ignore-scripts --ignore-pnpmfile"* ]] || fail untrusted-install
[[ ! -e "$T/wt/.env.local" ]] || fail untrusted-env
[[ ! -e "$T/wt/RAN" ]] || fail untrusted-commands

# full lifts it
(cd "$T/wt" && wtsetup >/dev/null)
[[ -e "$T/wt/RAN" ]] || fail full-commands
rm .cursor/worktrees.json
out=$(_worktree_setup "$T/wt" full)
[[ -f "$T/wt/.env.local" && "$out" != *ignore-scripts* ]] || fail full-env

echo "ok"
