# Consolidated PATH (set once at start, removes duplicates)
path=(
  $HOME/.opencode/bin
  $HOME/.local/bin
  "$HOME/Library/Application Support/fnm"
  $HOME/.pyenv/bin
  $HOME/Library/pnpm/bin
  $HOME/Library/pnpm
  $HOME/.bun/bin
  /opt/homebrew/bin

  $HOME/.kimi-code/bin
  $path
)
typeset -U path

# source antidote
source ~/.antidote/antidote.zsh

autoload -Uz compinit
compinit

# initialize plugins statically with ${ZDOTDIR:-~}/.zsh_plugins.txt
antidote load

# starship
eval "$(starship init zsh)"

# zoxide (smarter cd — use `z <dir>`, `zi` for interactive)
eval "$(zoxide init zsh)"

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"

# fnm (fast node manager - replaces nvm). The install script drops the
# binary in Application Support; versions stay in ~/.local/share/fnm.
export FNM_DIR="$HOME/.local/share/fnm"
eval "$(fnm env --use-on-cd)"

# pnpm
export PNPM_HOME="$HOME/Library/pnpm"

# pyenv shims are real executables. Do not wrap python/python3: agents exec
# the binary, and a shell function is not one.
export PYENV_ROOT="$HOME/.pyenv"
export PATH="$PYENV_ROOT/bin:$PATH"
eval "$(command pyenv init -)"

# Secrets from the Doppler "dotfiles" project. Reads Doppler's encrypted local
# cache (~60ms, a live fetch is ~1s) and refreshes it in the background for the next shell.
if command -v doppler &>/dev/null; then
  eval "$(doppler secrets download -p dotfiles -c dev --no-file --fallback-only 2>/dev/null \
    | jq -r 'to_entries[] | select(.key | startswith("DOPPLER_") | not) | "export \(.key)=\(.value | @sh)"')"
  doppler secrets download -p dotfiles -c dev --no-file >/dev/null 2>&1 &!
fi

# Source all function files
for f in ~/.zsh_functions/*.zsh; source $f



# herdr --remote uses the client's keys by default and drops [[keys.command]]
# bindings (cmd+r reviewr). Use the server's keys, which carry them.
herdr() {
  if (( ${@[(I)--remote]} && ! ${@[(I)--remote-keybindings]} )); then
    command herdr --remote-keybindings server "$@"
  else
    command herdr "$@"
  fi
}

# >>> grok installer >>>
export PATH="$HOME/.grok/bin:$PATH"
fpath=(~/.grok/completions/zsh $fpath)
autoload -Uz compinit && compinit -C
# <<< grok installer <<<

# >>> Wonderful Code terminal: ~/.wonderful-code/terminal/bin >>>
case ":$PATH:" in
  *":$HOME/.wonderful-code/terminal/bin:"*) ;;
  *) export PATH="${PATH:+$PATH:}$HOME/.wonderful-code/terminal/bin" ;;
esac
# <<< Wonderful Code terminal: ~/.wonderful-code/terminal/bin <<<

# TanStack Source CLI (src). Keep this exact line: the src installer looks for
# it and appends a copy when it is missing.
export PATH="$HOME/.source/bin:$PATH"
if [ -f "$HOME/.source/completions/_src" ] && (( $+functions[compdef] )); then source "$HOME/.source/completions/_src"; fi
