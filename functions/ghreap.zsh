# Reap Herdr agents whose branch's PR is already merged or closed.
#
# ghi / ghipr / ghwt start an agent per issue and nothing ever stopped them, so
# every finished ticket kept an agent and its worktree resident. This closes the
# loop: find agents sitting in a worktree whose PR is done, and remove the
# workspace (which stops the agent and deletes the worktree, same as ghwtrm).
#
# Usage: ghreap [-n|--dry-run] [-y|--yes] [--repo] [--merged]

# Agents that are safe to consider: in a linked worktree, not this pane, not busy.
# Reads `herdr agent list` JSON on stdin, prints: name<TAB>cwd<TAB>workspace_id
_ghsb_reap_candidates() {
  local pane="${1:-}"
  jq -r --arg pane "$pane" --arg home "$HOME" '
    .result.agents[]
    | select(.pane_id != $pane)
    | select(.agent_status != "working")
    | select(.cwd | startswith($home + "/.herdr/worktrees/") or startswith($home + "/.claude/worktrees/"))
    | [(.name // .agent), .cwd, (.workspace_id // "")] | @tsv
  '
}

# Linked worktrees of the current repo, with or without an agent. Skips this
# workspace and any workspace with a working agent.
# Reads `herdr worktree list` JSON on stdin; $1 = `herdr agent list` JSON.
# Prints: branch<TAB>path<TAB>workspace_id
_ghsb_reap_repo_candidates() {
  jq -r --argjson agents "$1" --arg self "${2:-}" '
    ([$agents.result.agents[] | select(.agent_status == "working") | .workspace_id] + [$self]) as $busy
    | .result.worktrees[]
    | select(.is_linked_worktree and (.branch // "") != "")
    | (.open_workspace_id // "") as $ws
    | select($ws == "" or ($busy | index($ws) | not))
    | [(if $ws == "" then "(no workspace)" else $ws end), .path, $ws] | @tsv
  '
}

# PR for a branch as JSON [{number,state}]. TanStack Source repos use src.
_ghsb_reap_pr() {
  local cwd="$1" branch="$2" origin repo
  origin=$(git -C "$cwd" remote get-url origin 2>/dev/null) || return 1
  if [[ "$origin" == *source.tanstack.com* ]]; then
    (cd "$cwd" && src pr list --head "$branch" --state all --json number,state --limit 1 2>/dev/null)
    return
  fi
  repo=$(sed -E 's#^git@github\.com:##; s#^https://github\.com/##; s#\.git$##' <<< "$origin")
  gh pr list -R "$repo" --head "$branch" --state all --json number,state --limit 1 2>/dev/null
}

ghreap() {
  local dry=false assume_yes=false repo_mode=false merged_only=false
  while (( $# )); do
    case "$1" in
      -n|--dry-run) dry=true ;;
      -y|--yes) assume_yes=true ;;
      --repo) repo_mode=true ;;
      --merged) merged_only=true ;;
      -h|--help)
        cat <<'EOF'
Usage: ghreap [-n|--dry-run] [-y|--yes] [--repo] [--merged]

Stops Herdr agents whose branch has a merged or closed PR — they are done
and only holding memory. The worktree is deleted too when it is clean and
pushed; when it still has uncommitted changes or unpushed commits the files
are kept and only the agent stops.

Skips: this pane, agents still working, and branches with no PR yet.

  -n, --dry-run   List what would be reaped, change nothing
  -y, --yes       Skip the confirmation prompt
  --repo          Every linked worktree of the current repo, with or without
                  an agent (default: agents in any repo)
  --merged        Only merged PRs, not closed-unmerged ones
EOF
        return 0 ;;
      *) echo "ghreap: unknown flag $1 (see --help)" >&2; return 1 ;;
    esac
    shift
  done

  command -v herdr >/dev/null 2>&1 || { echo "ghreap: herdr not found" >&2; return 1; }

  local agents candidates
  agents=$(herdr agent list 2>/dev/null) || { echo "ghreap: herdr agent list failed" >&2; return 1; }
  if $repo_mode; then
    candidates=$(herdr worktree list 2>/dev/null \
      | _ghsb_reap_repo_candidates "$agents" "${HERDR_WORKSPACE_ID:-}") \
      || { echo "ghreap: herdr worktree list failed (run from the repo)" >&2; return 1; }
  else
    candidates=$(_ghsb_reap_candidates "${HERDR_PANE_ID:-}" <<< "$agents")
  fi

  local -a ws_list path_list desc_list act_list
  local name cwd ws branch pr state num dirty unpushed
  while IFS=$'\t' read -r name cwd ws; do
    [[ -n "$cwd" && -d "$cwd" ]] || continue
    branch=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null) || continue
    [[ -n "$branch" && "$branch" != "HEAD" ]] || continue

    pr=$(_ghsb_reap_pr "$cwd" "$branch") || continue
    state=$(jq -r '.[0].state // ""' <<< "$pr")
    num=$(jq -r '.[0].number // ""' <<< "$pr")
    case "$state" in
      MERGED) ;;
      CLOSED) $merged_only && continue ;;
      *) continue ;;
    esac

    # The agent goes either way — its PR is done, so it is only holding memory.
    # The worktree only goes when nothing would be lost with it.
    dirty=$(git -C "$cwd" status --porcelain 2>/dev/null)
    unpushed=$(git -C "$cwd" log --oneline "@{upstream}..HEAD" 2>/dev/null)
    local why=""
    [[ -n "$dirty" ]] && why="uncommitted changes"
    [[ -n "$unpushed" ]] && why="${why:+$why, }unpushed commits"

    ws_list+=("$ws")
    path_list+=("$cwd")
    if [[ -n "$why" ]]; then
      act_list+=("close")
      desc_list+=("${name}  ${state} #${num}  ${branch} — stop agent, keep worktree (${why})")
    else
      act_list+=("remove")
      desc_list+=("${name}  ${state} #${num}  ${branch} — stop agent, remove worktree")
    fi
  done <<< "$candidates"

  if (( ${#path_list} == 0 )); then
    echo "Nothing to reap."
    return 0
  fi

  echo "Reapable (${#path_list}):"
  printf '  %s\n' "${desc_list[@]}"

  if $dry; then
    echo "(dry run — nothing removed)"
    return 0
  fi
  if ! $assume_yes; then
    local reply
    read -q "reply?Stop these agents and remove their worktrees? [y/N] " || { echo; echo "Aborted."; return 1; }
    echo
  fi

  local i ok
  for i in {1..${#path_list}}; do
    ok=false
    if [[ -n "${ws_list[$i]}" ]]; then
      if [[ "${act_list[$i]}" == remove ]]; then
        herdr worktree remove --workspace "${ws_list[$i]}" --force >/dev/null 2>&1 && ok=true
      else
        herdr workspace close "${ws_list[$i]}" >/dev/null 2>&1 && ok=true
      fi
    elif [[ "${act_list[$i]}" == remove ]]; then
      # No open workspace, so no agent: plain git removal (refuses dirty trees).
      git worktree remove "${path_list[$i]}" >/dev/null 2>&1 && ok=true
    else
      echo "  - ${desc_list[$i]} — no workspace open, left alone"
      continue
    fi
    $ok && echo "  reaped ${desc_list[$i]}" || echo "  ! failed ${desc_list[$i]}"
  done
}
