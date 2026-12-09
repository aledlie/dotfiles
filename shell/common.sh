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
# $OSTYPE avoids a uname fork; both shells set it.
case "${OSTYPE:-}" in
  darwin*) export PLATFORM=macos ;;
  linux*)  export PLATFORM=linux ;;
  *)       PLATFORM="$(uname -s)"; export PLATFORM ;;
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

[ -f "$SHELL_DIR/doppler-secrets.sh" ] && . "$SHELL_DIR/doppler-secrets.sh"
[ -f "$SHELL_DIR/otel.sh" ] && . "$SHELL_DIR/otel.sh"

# ---------- PATH ----------
# Prepend $1, removing any existing copies.
_path_prepend() {
  [ -d "$1" ] || return 0
  local _pp=":$PATH:"
  while :; do
    case "$_pp" in
      *":$1:"*) _pp=${_pp%%":$1:"*}:${_pp#*":$1:"} ;;
      *) break ;;
    esac
  done
  _pp=${_pp#:}
  _pp=${_pp%:}
  export PATH="$1${_pp:+:$_pp}"
}

# Re-run by zprofile after macOS path_helper.
_dotfiles_hoist_path() {
  _path_prepend "$HOME/.local/bin"
  _path_prepend "$HOME/.pub-cache/bin"
  # `brew shellenv` is slow (~71ms): eval once. Added before the mise shims so
  # they win (brew's python breaks on macOS 26).
  if [ -z "${HOMEBREW_PREFIX:-}" ]; then
    local _brew
    for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
      [ -x "$_brew" ] && { eval "$("$_brew" shellenv)"; break; }
    done
  fi
  if [ -n "${HOMEBREW_PREFIX:-}" ]; then
    _path_prepend "$HOMEBREW_PREFIX/sbin"
    _path_prepend "$HOMEBREW_PREFIX/bin"
  fi
  # For shells that never run `mise activate`.
  _path_prepend "$_dotfiles_mise_dir/shims"
}
_dotfiles_hoist_path

# pipx: mise's latest python (brew's lacks pyexpat on macOS 26); keeps a valid
# inherited value.
if [ ! -x "${PIPX_DEFAULT_PYTHON:-}" ]; then
  unset PIPX_DEFAULT_PYTHON
  _mise_py="$_dotfiles_mise_dir/installs/python/latest/bin/python3"
  [ -x "$_mise_py" ] && export PIPX_DEFAULT_PYTHON="$_mise_py"
  unset _mise_py
fi

# ---------- interactive/login only ----------
if [ -n "$_dotfiles_full" ]; then
  # Cache `$3...` output as $DOTFILES_CACHE_DIR/$1, rebuilt when $2 is newer.
  # Atomic write; caller sources it at top level (zsh scopes typeset to functions).
  _dotfiles_cache() {
    local cache="$DOTFILES_CACHE_DIR/$1" src="$2"; shift 2
    [ -s "$cache" ] && [ ! "$src" -nt "$cache" ] && return 0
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
     _dotfiles_cache dircolors.sh "$SHELL_DIR/dircolors" "$_dircolors_bin" "$SHELL_DIR/dircolors"; then
    . "$DOTFILES_CACHE_DIR/dircolors.sh"
  fi
  unset _dircolors_bin

  # Cached direnv hook (saves ~7ms).
  _direnv_shell="${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}"
  _direnv_bin="$(command -v direnv || true)"
  if [ -n "$_direnv_bin" ] &&
     _dotfiles_cache "direnv-hook.$_direnv_shell.sh" "$_direnv_bin" direnv hook "$_direnv_shell"; then
    . "$DOTFILES_CACHE_DIR/direnv-hook.$_direnv_shell.sh"
  fi
  unset _direnv_shell _direnv_bin
  unset -f _dotfiles_cache
fi

unset _dotfiles_full
