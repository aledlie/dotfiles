# Shared bash/zsh setup.

[ -n "$DOTFILES_DIR" ] || { printf '[dotfiles] DOTFILES_DIR is unset\n' >&2; return 1; }
[ -n "$SHELL_DIR" ] || { printf '[dotfiles] SHELL_DIR is unset\n' >&2; return 1; }

# ---------- load mode ----------
# zshenv sources this for every zsh, scripts included, and zsh expands aliases
# in scripts. So only interactive/login shells get aliases, functions, prompt and
# hooks. DOTFILES_FULL_INIT=1 forces full mode (tests).
_dotfiles_full="${DOTFILES_FULL_INIT:-}"
# zsh flags a login shell with `l` in $-; bash only reports it via shopt.
case $- in *i*|*l*) _dotfiles_full=1 ;; esac
[ -n "${BASH_VERSION:-}" ] && shopt -q login_shell && _dotfiles_full=1

# ---------- per-machine overrides ----------
# Sourced before the defaults below, so its values win. Must parse in bash and
# zsh; plain exports, no secrets. DOTFILES_LOCAL overrides the path.
# zsh presets HISTSIZE=30 SAVEHIST=0, which `${VAR:-default}` can't tell from a
# local.sh value; clear them so only local.sh's count (zsh keeps them special).
unset HISTSIZE HISTFILESIZE SAVEHIST
_dotfiles_local="${DOTFILES_LOCAL:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/local.sh}"
[ -f "$_dotfiles_local" ] && . "$_dotfiles_local"
unset _dotfiles_local

# ---------- environment ----------
_dotfiles_os="$(uname -s)"
case "$_dotfiles_os" in
  Darwin) export PLATFORM="macos" ;;
  Linux)  export PLATFORM="linux" ;;
  *)      export PLATFORM="$_dotfiles_os" ;;
esac
unset _dotfiles_os
export CODE_DIR="${CODE_DIR:-$HOME/Developer/code}"   # project checkout root
export SENTRY_DISPLAY_NAME="${SENTRY_DISPLAY_NAME:-integrity}"
export SENTRY_ORG_SLUG="${SENTRY_ORG_SLUG:-integrity-jq}"
export LANG="${LANG:-en_US.UTF-8}"
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-$EDITOR}"
export HISTSIZE="${HISTSIZE:-50000}" HISTFILESIZE="${HISTFILESIZE:-100000}" \
  SAVEHIST="${SAVEHIST:-50000}"
export DOTFILES_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
[ -d "$DOTFILES_CACHE_DIR" ] || mkdir -p "$DOTFILES_CACHE_DIR"
# Mirrors mise's own data-dir resolution; not exported.
_dotfiles_mise_dir="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"

[ -f "$SHELL_DIR/doppler-secrets.sh" ] && . "$SHELL_DIR/doppler-secrets.sh"
[ -f "$SHELL_DIR/otel.sh" ] && . "$SHELL_DIR/otel.sh"

# ---------- PATH ----------
# Prepend, moving an existing entry to the front.
_path_prepend() {
  [ -d "$1" ] || return 0
  _pp=":$PATH:"
  # Splice out each ":$1:" (prefix before it + suffix after it), one per pass.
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

# Also re-run by zprofile after macOS path_helper.
_dotfiles_hoist_path() {
  _path_prepend "$HOME/.local/bin"
  _path_prepend "$HOME/.pub-cache/bin"
  # `brew shellenv` costs ~71ms: eval once, then just reposition bin dirs on
  # re-runs. Must precede mise shims (brew's python breaks on macOS 26).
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
  # Shims serve shells that never run `mise activate` (scripts, `zsh -c`).
  _path_prepend "$_dotfiles_mise_dir/shims"
}
_dotfiles_hoist_path

# pipx: use mise's latest python (brew's lacks pyexpat on macOS 26). Path check,
# not a `mise` spawn. Inherited values are kept only if they still exist.
if [ ! -x "${PIPX_DEFAULT_PYTHON:-}" ]; then
  unset PIPX_DEFAULT_PYTHON
  _mise_py="$_dotfiles_mise_dir/installs/python/latest/bin/python3"
  [ -x "$_mise_py" ] && export PIPX_DEFAULT_PYTHON="$_mise_py"
  unset _mise_py
fi

# ---------- interactive/login only ----------
if [ -n "$_dotfiles_full" ]; then
  # Regenerate $DOTFILES_CACHE_DIR/$1 from `$3...` when missing or older than $2.
  # Written via a temp file so a concurrent shell never sources a partial one.
  # The caller sources the result at top level (zsh scopes typeset to functions).
  _dotfiles_cache() {
    local cache="$DOTFILES_CACHE_DIR/$1" src="$2"; shift 2
    [ -s "$cache" ] && [ ! "$src" -nt "$cache" ] && return 0
    "$@" > "$cache.$$" && mv -f "$cache.$$" "$cache" || { rm -f "$cache.$$"; return 1; }
  }

  [ -f "$SHELL_DIR/functions.sh" ] && . "$SHELL_DIR/functions.sh"
  [ -f "$SHELL_DIR/aliases.sh" ] && . "$SHELL_DIR/aliases.sh"

  if [ -f "$DOTFILES_DIR/git/git-prompt.sh" ]; then
    . "$DOTFILES_DIR/git/git-prompt.sh"
    export GIT_PS1_SHOWDIRTYSTATE=1 GIT_PS1_SHOWSTASHSTATE=1 \
      GIT_PS1_SHOWUNTRACKEDFILES=1 GIT_PS1_SHOWUPSTREAM="auto"
  fi

  # GNU ls colors if supported (-d . keeps the probe cheap).
  if ls --color=auto -d . >/dev/null 2>&1; then
    alias _plain_ls='ls --color=auto'
  else
    alias _plain_ls='ls -G'
  fi

  # dircolors: GNU coreutils, g-prefixed on Homebrew.
  _dircolors_bin="$(command -v dircolors || command -v gdircolors || true)"
  if [ -n "$_dircolors_bin" ] && [ -f "$SHELL_DIR/dircolors" ] &&
     _dotfiles_cache dircolors.sh "$SHELL_DIR/dircolors" "$_dircolors_bin" "$SHELL_DIR/dircolors"; then
    . "$DOTFILES_CACHE_DIR/dircolors.sh"
  fi
  unset _dircolors_bin

  # direnv hook (saves ~7ms), keyed on the binary's mtime. The hook bakes in
  # direnv's real path (mise's stable latest/ link), so upgrades keep working.
  _direnv_shell="${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}"
  _direnv_bin="$(command -v direnv || true)"
  if [ -n "$_direnv_shell" ] && [ -n "$_direnv_bin" ] &&
     _dotfiles_cache "direnv-hook.$_direnv_shell.sh" "$_direnv_bin" direnv hook "$_direnv_shell"; then
    . "$DOTFILES_CACHE_DIR/direnv-hook.$_direnv_shell.sh"
  fi
  unset _direnv_shell _direnv_bin
  unset -f _dotfiles_cache
fi

unset _dotfiles_full
