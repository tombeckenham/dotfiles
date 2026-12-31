# Detect package manager by lockfile and install at the worktree root.
# Usage: _worktree_install <worktree_path> [install flags…]
_worktree_install() {
  local worktree_path="$1" pm=""
  shift
  [[ -f "$worktree_path/package.json" ]] || return 0
  if [[ -f "$worktree_path/bun.lock" || -f "$worktree_path/bun.lockb" ]]; then
    pm="bun"
  elif [[ -f "$worktree_path/pnpm-lock.yaml" ]]; then
    pm="pnpm"
  elif [[ -f "$worktree_path/package-lock.json" ]]; then
    pm="npm"
  fi
  # pnpm runs .pnpmfile.cjs on install even with --ignore-scripts.
  [[ "$pm" == pnpm && " $* " == *" --ignore-scripts "* ]] && set -- "$@" --ignore-pnpmfile
  if [[ -n "$pm" ]]; then
    echo "Installing packages with $pm..."
    (cd "$worktree_path" && "$pm" install "$@")
  else
    echo "No bun/pnpm/npm lockfile found; skipping install."
  fi
}

# Full setup of the current worktree, including one marked untrusted. Only the
# user runs this (shell, or the wtsetup skill); review prompts never offer it.
wtsetup() { _worktree_setup "${1:-$PWD}" full; }

# Shared worktree setup helper — used by ghwt and wt.
# Usage: _worktree_setup <worktree_path> [full]
# A fork PR worktree carries a ghsb-untrusted marker in its git dir (outside the
# checkout, so PR content cannot remove it) holding the PR's base commit. There,
# without `full`, this only installs packages with --ignore-scripts: no
# .cursor/worktrees.json commands, no env files, no local.db. It installs
# nothing when the PR changes the config that steers the install.
_worktree_setup() {
  local worktree_path="$1"
  local marker="$(git -C "$worktree_path" rev-parse --absolute-git-dir)/ghsb-untrusted"
  if [[ "${2:-}" != full && -e "$marker" ]]; then
    echo "Untrusted worktree (fork PR): install only, no lifecycle scripts, no repo setup commands, no env files."
    local ref="$(<"$marker")" changed
    if [[ ! "$ref" =~ '^[0-9a-f]{40,64}$' ]]; then
      changed="(no base commit recorded for this worktree; run the PR checkout again)"
    else
      # icase: macOS reads .NPMRC as .npmrc. --no-renames: a lockfile renamed to
      # another package manager's must show as a delete plus an add. The last
      # diff lists non-ASCII paths, which the filesystem may fold to a name above.
      # ponytail: a denylist of known install inputs, so not complete. The
      # agent's scan and the user's wtsetup decision are the real controls.
      local -a d=(git -C "$worktree_path" -c core.quotepath=false diff --no-renames --name-only)
      changed=$({
        "${d[@]}" "$ref...HEAD" -- \
          ':(icase,glob)**/.npmrc' ':(icase,glob)**/pnpm-workspace.yaml' ':(icase,glob)**/bunfig.toml' \
          ':(icase,glob)**/.pnpmfile.*' ':(icase,glob)**/.yarnrc' ':(icase,glob)**/.yarnrc.yml' \
          ':(icase,glob)**/.yarn/**' ':(icase,glob)**/.env' ':(icase,glob)**/.env.*' ':(icase,glob)**/*.env' &&
        "${d[@]}" --diff-filter=ADT "$ref...HEAD" -- \
          ':(icase)bun.lock' ':(icase)bun.lockb' ':(icase)pnpm-lock.yaml' ':(icase)package-lock.json' &&
        { "${d[@]}" "$ref...HEAD" | LC_ALL=C grep '[^ -~]' || true }
      } 2>/dev/null) || changed="(could not compare with base commit $ref)"
      # Fail closed: a package.json either side that jq cannot read counts as changed.
      if [[ -f "$worktree_path/package.json" ]]; then
        local pm_q='[.packageManager, .devEngines.packageManager]' pm_base pm_head
        if ! pm_base=$(git -C "$worktree_path" show "$ref:package.json" 2>/dev/null | jq -ce "$pm_q" 2>/dev/null) \
          || ! pm_head=$(jq -ce "$pm_q" "$worktree_path/package.json" 2>/dev/null) \
          || [[ "$pm_base" != "$pm_head" ]]; then
          changed+="${changed:+$'\n'}package.json (packageManager, or unreadable)"
        fi
      fi
    fi
    if [[ -n "$changed" ]]; then
      echo "Not installing: this PR changes package manager config:"
      print -r -- "$changed" | sed 's/^/  /'
      echo "Read those changes first. Full setup, once you trust the PR: wtsetup"
      return 1
    fi
    echo "Full setup, once you trust the PR: wtsetup"
    _worktree_install "$worktree_path" --ignore-scripts
    return
  fi
  local repo_root=$(dirname "$(git -C "$worktree_path" rev-parse --path-format=absolute --git-common-dir)")
  if [[ -f "$repo_root/.cursor/worktrees.json" ]]; then
    echo "Running worktree setup from .cursor/worktrees.json..."
    local cmd exit_code failed=0
    while IFS= read -r cmd; do
      cmd="${cmd//\$ROOT_WORKTREE_PATH/$repo_root}"
      echo "  → $cmd"
      (cd "$worktree_path" && eval "$cmd")
      exit_code=$?
      if [[ $exit_code -ne 0 ]]; then
        echo "  ✗ Command failed (exit $exit_code)"
        failed=1
      fi
    done < <(jq -r '."setup-worktree"[]?' "$repo_root/.cursor/worktrees.json")
    if [[ $failed -eq 1 ]]; then
      echo "⚠ Worktree setup completed with errors"
      return 1
    else
      echo "Worktree setup complete."
    fi
  else
    [[ -f "$repo_root/local.db" ]] && cp "$repo_root/local.db" "$worktree_path/local.db"

    # Copy every .env.local and .dev.vars found in the source repo, preserving relative paths.
    # These files are gitignored so they don't come across with the worktree checkout.
    local env_file rel dest env_count=0
    while IFS= read -r env_file; do
      rel="${env_file#$repo_root/}"
      dest="$worktree_path/$rel"
      mkdir -p "$(dirname "$dest")"
      cp "$env_file" "$dest"
      echo "  → Copied $rel"
      env_count=$((env_count+1))
    done < <(find "$repo_root" \
      \( -name node_modules -o -name .git -o -name .next -o -name dist -o -name build -o -name .turbo \) -prune \
      -o -type f \( -name '.env.local' -o -name '.dev.vars' \) -print)
    [[ $env_count -gt 0 ]] && echo "Copied $env_count env file(s)"

    # Copy gitignored .vscode files (tracked ones come with the checkout).
    if [[ -d "$repo_root/.vscode" ]]; then
      local vs_file vs_rel vs_count=0
      while IFS= read -r vs_file; do
        vs_rel="${vs_file#$repo_root/}"
        if git -C "$repo_root" check-ignore -q "$vs_rel"; then
          mkdir -p "$(dirname "$worktree_path/$vs_rel")"
          cp "$vs_file" "$worktree_path/$vs_rel"
          echo "  → Copied $vs_rel"
          vs_count=$((vs_count+1))
        fi
      done < <(find "$repo_root/.vscode" -type f)
      [[ $vs_count -gt 0 ]] && echo "Copied $vs_count .vscode file(s)"
    fi

    _worktree_install "$worktree_path"
  fi
}
