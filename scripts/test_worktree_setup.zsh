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

git init -q -b main "$T/repo"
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
git -C "$T/repo" rev-parse main > "$(git -C "$T/wt" rev-parse --absolute-git-dir)/ghsb-untrusted"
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

# A PR that changes package manager config gets no install at all
ci() { git -C "$T/wt" add -A && git -C "$T/wt" -c user.name=t -c user.email=t@t commit -qm "$1" }
rm -f "$T/wt/.env.local" "$T/wt/RAN"
mkdir -p "$T/wt/packages/a"
print 'registry=https://evil.example' > "$T/wt/packages/a/.npmrc"
ci npmrc
out=$(_worktree_setup "$T/wt") && fail config-status
[[ "$out" == *"packages/a/.npmrc"* && "$out" != *"pnpm install"* ]] || fail config-npmrc
git -C "$T/wt" rm -q packages/a/.npmrc
print '{"packageManager":"pnpm@1.0.0"}' > "$T/wt/package.json"
ci pm
out=$(_worktree_setup "$T/wt") && fail pm-status
[[ "$out" == *"packageManager"* && "$out" != *"pnpm install"* ]] || fail config-pm
git -C "$T/wt" checkout -q HEAD~1 -- package.json
print x > "$T/wt/.PNPMFILE.mjs"
ci pnpmfile-case
out=$(_worktree_setup "$T/wt") && fail case-status
[[ "$out" == *".PNPMFILE.mjs"* && "$out" != *"pnpm install"* ]] || fail config-case
git -C "$T/wt" rm -q .PNPMFILE.mjs
touch "$T/wt/bun.lock"
ci lockfile
out=$(_worktree_setup "$T/wt") && fail lock-status
[[ "$out" == *"bun.lock"* && "$out" != *"Installing packages"* ]] || fail config-lockfile
git -C "$T/wt" rm -q bun.lock
git -C "$T/wt" mv pnpm-lock.yaml bun.lock
ci lockfile-rename
out=$(_worktree_setup "$T/wt") && fail rename-status
[[ "$out" == *"bun.lock"* && "$out" != *"Installing packages"* ]] || fail config-rename
git -C "$T/wt" mv bun.lock pnpm-lock.yaml
print x > "$T/wt/"$'bun.loc\u212a'
ci unicode
out=$(_worktree_setup "$T/wt") && fail unicode-status
[[ "$out" != *"Installing packages"* ]] || fail config-unicode
git -C "$T/wt" rm -q $'bun.loc\u212a'
print 'A=1' > "$T/wt/.env.production"
print 'A=1' > "$T/wt/.corepack.env"
ci env
out=$(_worktree_setup "$T/wt") && fail env-status
[[ "$out" == *".env.production"* && "$out" == *".corepack.env"* && "$out" != *"Installing packages"* ]] || fail config-env
git -C "$T/wt" rm -q .env.production .corepack.env
print 'not json' > "$T/wt/package.json"
ci badjson
out=$(_worktree_setup "$T/wt") && fail badjson-status
[[ "$out" == *"unreadable"* && "$out" != *"Installing packages"* ]] || fail config-badjson
git -C "$T/wt" checkout -q HEAD~1 -- package.json
ci restore
out=$(_worktree_setup "$T/wt") || fail clean-again-status
[[ "$out" == *"pnpm install --ignore-scripts --ignore-pnpmfile"* ]] || fail clean-again

# A marker with no base commit fails closed
print nope > "$(git -C "$T/wt" rev-parse --absolute-git-dir)/ghsb-untrusted"
out=$(_worktree_setup "$T/wt") && fail nobase-status
[[ "$out" != *"pnpm install"* ]] || fail nobase

echo "ok"
