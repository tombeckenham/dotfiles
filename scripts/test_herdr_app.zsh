#!/usr/bin/env zsh
# Herdr app launch: worktree→space mapping, new space / tab / existing agent, and TUI vs app detection.
export GHSB_HOME=$(mktemp -d)
source "${0:A:h}/../functions/_ghsb_common.zsh"
fail() { echo "FAIL $1"; exit 1 }

unset HERDR_PANE_ID HERDR_WORKSPACE_ID
export HC_TERMINAL_ID=t1
_ghsb_in_app || fail in-app
HERDR_PANE_ID=w1:p1 _ghsb_in_app && fail tui-wins
HC_TERMINAL_ID= _ghsb_in_app && fail plain-terminal

repo=$(mktemp -d); repo=${repo:A}
git -C "$repo" init -q -b main
git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
git -C "$repo" worktree add -q -b 42-foo "$repo/wt" || fail setup

calls=$GHSB_HOME/calls
SPACES='{"spaces":[]}'
herdr() { fail "herdr TUI called: $*" }
herdr-app() {
  if [[ "$1" == ls ]]; then print -r -- "$SPACES"; return; fi
  print -r -- "$2 $3" >> "$calls"; print '{"terminal":"t9","pane":"p9"}'
}
hc() { print -r -- "hc $1 $2 $3" >> "$calls" }
_ghsb_claude_trust_worktree() { : }

# Plain terminal: the app is used when its window answers
unset HC_TERMINAL_ID
_ghsb_require_herdr_pane ghi || fail require-app
_ghsb_in_app || fail plain-uses-app
export HC_TERMINAL_ID=t1
typeset -gA GHSB_CHECKOUT
export HERDR_WORKTREES_DIR=$GHSB_HOME/wts
_ghsb_init_dirs; print '{}' > "$(_ghsb_session_path s)"

# No space yet: one space.new with the agent and prompt, not focused
_ghsb_herdr_wt_ensure_branch "$repo" 42-foo 42-foo >/dev/null
_ghsb_herdr_wt_apply_checkout
[[ "${GHSB_CHECKOUT[worktree]}" == "$repo/wt" && -z "${GHSB_CHECKOUT[herdr_workspace]}" ]] || fail checkout
GHSB_CHECKOUT[issue]=42 GHSB_CHECKOUT[branch]=42-foo
prompt=$'/review "x" $HOME\nline 2'
_ghsb_launch_in_current_space l "$repo/wt" claude "$prompt" s --no-focus >/dev/null || fail launch
[[ "$(<$calls)" == "space.new "* ]] || fail space-new
jq -e --arg p "$prompt" --arg f "$repo/wt" '
  .focus == false and .name == "42-foo" and .folder == $f
  and .argv[-1] == $p and .argv[-4:-1] == ["claude","--permission-mode","auto"]' \
  <<< "${$(<$calls)#* }" >/dev/null || fail space-args
[[ "$(_ghsb_app_agent_argv opencode hi | jq -c '.[-3:]')" == '["opencode","--prompt","hi"]' ]] || fail opencode-argv

# Space with a live agent: the prompt goes there
SPACES=$(jq -nc --arg f "$repo/wt" '{spaces:[{id:"sp1",machine:null,folder:$f,tabs:[{terminals:[{terminal:"t9",app:"claude-code",status:"idle"}]}]}]}')
[[ "$(_ghsb_herdr_wt_find_branch "$repo" 42-foo)" == "$repo/wt"$'\t'sp1$'\t'42-foo ]] || fail find-branch
[[ "$(_ghsb_workspace_list | jq -r '.result.workspaces[].workspace_id')" == sp1 ]] || fail list
_ghsb_herdr_wt_ensure_branch "$repo" 42-foo 42-foo >/dev/null
_ghsb_herdr_wt_apply_checkout
: > "$calls"
_ghsb_launch_in_current_space l "$repo/wt" claude hello s --no-focus >/dev/null || fail relaunch
[[ "$(<$calls)" == "hc send t9 hello" ]] || fail send

# Space whose agent has exited: new tab in it
SPACES=$(jq -c '.spaces[0].tabs[0].terminals[0] += {app:null,status:null}' <<< "$SPACES")
: > "$calls"
_ghsb_launch_in_current_space l "$repo/wt" grok hello s >/dev/null || fail tab
[[ "$(<$calls)" == "tab.new "*'"space":"sp1"'* ]] || fail tab-new
[[ "$(_ghsb_session_get s herdr_workspace)" == sp1 ]] || fail session

# Annotator: a right split beside the agent on the PR's base, once per tab
export HERDR_APP_HOME=$GHSB_HOME/app
_ghsb_launch_in_current_space l "$repo/wt" claude hello s >/dev/null
SPACES=$(jq -c '.spaces[0].tabs = [{id:"tb0",terminals:[{terminal:"t1",pane:"p1"}]},{id:"tb1",terminals:[{terminal:"t9",pane:"p9"}]}]' <<< "$SPACES")
DOC='{"result":{"value":{"spaces":[{"tabs":[{"id":"tb0","root":{"children":[{"content":{"mod":"annotator"}}]}},{"id":"tb1","root":{"content":{"terminal":"t9"}}}]}]}}}'
hc() { [[ "$1" == connect ]] && { cat >/dev/null; print -r -- "$DOC" } }
GHSB_CHECKOUT[diff_base]=origin/dev
: > "$calls"
_ghsb_app_open_annotator "$repo/wt" true 2>/dev/null; [[ ! -s "$calls" ]] || fail annotator-missing
mkdir -p "$HERDR_APP_HOME/mods/annotator"; touch "$HERDR_APP_HOME/mods/annotator/mod.json"
_ghsb_app_open_annotator "$repo/wt" true || fail annotator
[[ "$(sed -n 2p "$calls")" == 'pane.focus {"terminal":"t9"}' ]] || fail annotator-focus
jq -e --arg f "$repo/wt" '.pane == "p9" and .mod == "annotator" and .props.tab == "tb1" and .props.space == "sp1"
  and .props.scope == {repo:$f,machine:null,comparison:{mode:"branch",base:"origin/dev"}}
  and .props.base_explicit' <<< "${$(sed -n 1p "$calls")#pane.split }" >/dev/null || fail annotator-args
: > "$calls"
_ghsb_app_open_annotator "$repo/wt" false; [[ "$(wc -l < "$calls")" -eq 1 ]] || fail annotator-no-focus
DOC=${DOC/'"terminal":"t9"'/'"mod":"annotator"'}
: > "$calls"
_ghsb_app_open_annotator "$repo/wt" true; [[ ! -s "$calls" ]] || fail annotator-twice

# A branch with no worktree gets one
git -C "$repo" branch 43-bar
_worktree_setup() { : }
_ghsb_herdr_wt_ensure_branch "$repo" 43-bar 43-bar >/dev/null 2>&1 || fail create
[[ -e "${GHSB_HERDR_WT[path]}/.git" && -z "${GHSB_HERDR_WT[workspace_id]:-}" ]] || fail created

rm -rf "$repo" "$GHSB_HOME"
echo OK
