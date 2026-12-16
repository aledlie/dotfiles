# Shared bash/zsh setup.

[ -n "$DOTFILES_DIR" ] || { printf '[dotfiles] DOTFILES_DIR is unset\n' >&2; return 1; }
[ -n "$SHELL_DIR" ] || { printf '[dotfiles] SHELL_DIR is unset\n' >&2; return 1; }

# ---------- load mode ----------
# zsh expands aliases in scripts, so only interactive/login shells get aliases,
# functions, prompt and hooks. DOTFILES_FULL_INIT=1 forces it (tests).
_dotfiles_full="${DOTFILES_FULL_INIT:-}"
case $- in *i*|*l*) _dotfiles_full=1 ;; esac
[ -n "${BASH_VERSION:-}" ] && shopt -q login_shell && _dotfiles_full=1

# ---------- per-machine overrides ----------
# Sourced first so its values win; sole source of history sizes. bash/zsh-safe,
# no secrets. DOTFILES_LOCAL overrides the path.
_dotfiles_local="${DOTFILES_LOCAL:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/local.sh}"
[ -f "$_dotfiles_local" ] && . "$_dotfiles_local"
unset _dotfiles_local

# ---------- environment ----------
# bash/zsh set $OSTYPE, saving a uname fork; other shells fall back to uname.
case "${OSTYPE:-$(uname -s)}" in
  darwin*|Darwin) export PLATFORM=macos ;;
  linux*|Linux)   export PLATFORM=linux ;;
  *)              PLATFORM="$(uname -s)"; export PLATFORM ;;
esac
export CODE_DIR="${CODE_DIR:-$HOME/Developer/code}"
export SENTRY_DISPLAY_NAME="${SENTRY_DISPLAY_NAME:-integrity}"
export SENTRY_ORG_SLUG="${SENTRY_ORG_SLUG:-integrity-jq}"
export LANG="${LANG:-en_US.UTF-8}"
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-$EDITOR}"
export DOTFILES_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
[ -d "$DOTFILES_CACHE_DIR" ] || mkdir -p "$DOTFILES_CACHE_DIR"
# mise's data dir; kept (unexported) for zprofile's re-run of the PATH hoist.
_dotfiles_mise_dir="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"

# ---------- PATH ----------
# Prepend $1, removing any existing copies.
_path_prepend() {
  [ -d "$1" ] || return 0
  _pp=":$PATH:"
  while :; do
    case "$_pp" in
      *":$1:"*) _pp=${_pp%%":$1:"*}:${_pp#*":$1:"} ;;
      *) break ;;
    esac
  done
  _pp=${_pp#:}
  _pp=${_pp%:}
  export PATH="$1${_pp:+:$_pp}"
  unset _pp
}

# Re-run by zprofile after macOS path_helper.
_dotfiles_hoist_path() {
  _path_prepend "$HOME/.local/bin"
  _path_prepend "$HOME/.pub-cache/bin"
  # `brew shellenv` is slow (~71ms): eval once. Added before the mise shims so
  # they win (brew's python breaks on macOS 26).
  if [ -z "${HOMEBREW_PREFIX:-}" ]; then
    for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
      [ -x "$_brew" ] && { eval "$("$_brew" shellenv)"; break; }
    done
    unset _brew
  fi
  if [ -n "${HOMEBREW_PREFIX:-}" ]; then
    _path_prepend "$HOMEBREW_PREFIX/sbin"
    _path_prepend "$HOMEBREW_PREFIX/bin"
  fi
  # OrbStack's docker, docker-compose and kubectl, ahead of Homebrew's docker.
  _path_prepend /Applications/OrbStack.app/Contents/MacOS/xbin
  # For shells that never run `mise activate`.
  _path_prepend "$_dotfiles_mise_dir/shims"
}
_dotfiles_hoist_path

# _dotfiles_expired EPOCH TTL: true when EPOCH (seconds; non-numeric counts as 0,
# i.e. never refreshed) is more than TTL seconds ago. Used by the hourly
# refreshes below; $EPOCHSECONDS (zshenv loads it) avoids a `date` fork where
# the shell has it. Left defined, like _dotfiles_cache: a re-sourced rc file
# must still find it.
_dotfiles_expired() {
  case $1 in ''|*[!0-9]*) set -- 0 "$2" ;; esac
  [ $(( ${EPOCHSECONDS:-$(date +%s)} - $1 )) -gt "$2" ]
}

# After the hoist: doppler-secrets.sh looks up doppler and jq on PATH.
[ -f "$SHELL_DIR/doppler-secrets.sh" ] && . "$SHELL_DIR/doppler-secrets.sh"
[ -f "$SHELL_DIR/otel.sh" ] && . "$SHELL_DIR/otel.sh"

# ---------- interactive/login only ----------
# Scripts stop here: PATH, exports and Doppler helpers only. Nothing above
# starts a process in the background or touches the network.
[ -n "$_dotfiles_full" ] || { unset _dotfiles_full; return 0; }
unset _dotfiles_full

# _dotfiles_cache NAME SRC... -- CMD...: cache CMD's output as
# $DOTFILES_CACHE_DIR/NAME, rebuilt when missing or older than any SRC. Atomic
# write; callers source it at top level (zsh scopes typeset to functions).
# Left defined: zshrc and bashrc call it, and `source ~/.zshrc` re-runs zshrc
# without re-running this file.
_dotfiles_cache() {
  local cache="$DOTFILES_CACHE_DIR/$1" stale=; shift
  [ -s "$cache" ] || stale=1
  while [ $# -gt 0 ] && [ "$1" != -- ]; do
    [ "$1" -nt "$cache" ] && stale=1
    shift
  done
  shift
  [ -n "$stale" ] || return 0
  "$@" > "$cache.$$" && mv -f "$cache.$$" "$cache" || { rm -f "$cache.$$"; return 1; }
}

[ -f "$SHELL_DIR/functions.sh" ] && . "$SHELL_DIR/functions.sh"
[ -f "$SHELL_DIR/aliases.sh" ] && . "$SHELL_DIR/aliases.sh"

if [ -f "$DOTFILES_DIR/git/git-prompt.sh" ]; then
  . "$DOTFILES_DIR/git/git-prompt.sh"
  # shellcheck disable=SC2034  # read by __git_ps1
  GIT_PS1_SHOWDIRTYSTATE=1 GIT_PS1_SHOWSTASHSTATE=1 \
    GIT_PS1_SHOWUNTRACKEDFILES=1 GIT_PS1_SHOWUPSTREAM="auto"
fi

_dircolors_bin="$(command -v dircolors || command -v gdircolors || true)"
if [ -n "$_dircolors_bin" ] && [ -f "$SHELL_DIR/dircolors" ] &&
   _dotfiles_cache dircolors.sh "$SHELL_DIR/dircolors" -- "$_dircolors_bin" "$SHELL_DIR/dircolors"; then
  . "$DOTFILES_CACHE_DIR/dircolors.sh"
fi
unset _dircolors_bin

# Cached direnv hook (saves ~7ms).
_direnv_shell="${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}"
_direnv_bin="$(command -v direnv || true)"
if [ -n "$_direnv_bin" ] &&
   _dotfiles_cache "direnv-hook.$_direnv_shell.sh" "$_direnv_bin" -- direnv hook "$_direnv_shell"; then
  . "$DOTFILES_CACHE_DIR/direnv-hook.$_direnv_shell.sh"
fi
unset _direnv_shell _direnv_bin

[ -f "$SHELL_DIR/claude.sh" ] && . "$SHELL_DIR/claude.sh"

# Hourly background refresh (network): never in scripts. Guarded like the
# `[ -f ]` sources above, so a missing file costs no startup error; `if`, not
# `&&`, so a missing one leaves this file's exit status 0.
if command -v _doppler_refresh_projects >/dev/null 2>&1; then _doppler_refresh_projects; fi
