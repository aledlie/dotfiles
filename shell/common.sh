# Shared bash/zsh setup.

[[ -n "$DOTFILES_DIR" ]] || { printf '[dotfiles] DOTFILES_DIR is unset\n' >&2; return 1; }
[[ -n "$SHELL_DIR" ]] || { printf '[dotfiles] SHELL_DIR is unset\n' >&2; return 1; }
# ---------- load mode ----------
# zshenv sources this for every zsh, scripts included, and zsh expands aliases
# in scripts. So only interactive/login shells get aliases, functions, prompt and
# hooks. DOTFILES_FULL_INIT=1 forces full mode (tests).
_dotfiles_full="${DOTFILES_FULL_INIT:-}"
case $- in *i*) _dotfiles_full=1 ;; esac
if [ -z "$_dotfiles_full" ]; then
  if [ -n "${ZSH_VERSION:-}" ]; then
    [[ -o login ]] && _dotfiles_full=1
  elif [ -n "${BASH_VERSION:-}" ]; then
    shopt -q login_shell && _dotfiles_full=1
  fi
fi

# ---------- per-machine overrides ----------
# Sourced in every shell before the defaults below, so its values win. Must parse
# in bash and zsh; plain exports, no secrets. DOTFILES_LOCAL overrides the path.
_dotfiles_local="${DOTFILES_LOCAL:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/local.sh}"
[[ -f "$_dotfiles_local" ]] && source "$_dotfiles_local"
unset _dotfiles_local
# Project checkout root; aliases.sh uses it.
export CODE_DIR="${CODE_DIR:-$HOME/Developer/code}"
# Mirrors mise's own data-dir resolution; not exported.
_dotfiles_mise_dir="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"

# ---------- aliases  ----------
if [ -n "$_dotfiles_full" ] && [[ -f "$SHELL_DIR/aliases.sh" ]]; then
  source "$SHELL_DIR/aliases.sh"
fi
# ---------- secrets  ----------
[[ -f "$SHELL_DIR/doppler-secrets.sh" ]] && source "$SHELL_DIR/doppler-secrets.sh"
# ---------- otel config ----------
[[ -f "$SHELL_DIR/otel.sh" ]] && source "$SHELL_DIR/otel.sh"
# ---------- helpers  ----------
if [ -n "$_dotfiles_full" ] && [[ -f "$SHELL_DIR/functions.sh" ]]; then
  source "$SHELL_DIR/functions.sh"
fi
# ---------- git prompt  ----------
if [ -n "$_dotfiles_full" ]; then
[[ -f "$DOTFILES_DIR/git/git-prompt.sh" ]] && {
  source "$DOTFILES_DIR/git/git-prompt.sh"
  export GIT_PS1_SHOWDIRTYSTATE=1
  export GIT_PS1_SHOWSTASHSTATE=1
  export GIT_PS1_SHOWUNTRACKEDFILES=1
  export GIT_PS1_SHOWUPSTREAM="auto"
}
fi
# ---------- platform detection ----------
case "$OSTYPE" in
  darwin*)  export PLATFORM="macos"  ;;
  linux*)   export PLATFORM="linux"  ;;
  *)        export PLATFORM="$OSTYPE" ;;
esac

# ---------- Sentry ----------
export SENTRY_DISPLAY_NAME="${SENTRY_DISPLAY_NAME:-integrity}"
export SENTRY_ORG_SLUG="${SENTRY_ORG_SLUG:-integrity-jq}"

# ---------- shell quality-of-life ----------
export LANG="${LANG:-en_US.UTF-8}"
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-$EDITOR}"
export HISTSIZE=50000
export HISTFILESIZE=100000
export SAVEHIST=50000

# ---------- PATH ----------
# Prepend, moving an existing entry to the front.
_path_prepend() {
  [ -d "$1" ] || return 0
  PATH=":$PATH:"
  while [[ "$PATH" == *":$1:"* ]]; do PATH="${PATH//":$1:"/:}"; done
  PATH="${PATH#:}"
  PATH="${PATH%:}"
  export PATH="$1:$PATH"
}

_dotfiles_hoist_path() {
  _path_prepend "$HOME/.local/bin"
  _path_prepend "$HOME/.pub-cache/bin"
  # `brew shellenv` costs ~71ms: eval once, then just reposition bin dirs on
  # re-runs. Must precede mise shims (brew's python breaks on macOS 26).
  if [ -z "${HOMEBREW_PREFIX:-}" ]; then
    for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
      if [ -x "$_brew" ]; then eval "$("$_brew" shellenv)"; break; fi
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

# Cache for expensive init output (dircolors, direnv hook, tput).
export DOTFILES_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
[[ -d "$DOTFILES_CACHE_DIR" ]] || mkdir -p "$DOTFILES_CACHE_DIR"

if [ -n "$_dotfiles_full" ]; then

# GNU ls colors if supported (-d . keeps the probe cheap).
if ls --color=auto -d . >/dev/null 2>&1; then
  alias _plain_ls='ls --color=auto'
else
  alias _plain_ls='ls -G'
fi

# Cached dircolors output (GNU coreutils; g-prefixed on Homebrew).
_dircolors_bin="$(command -v dircolors || command -v gdircolors || true)"
if [[ -f "$SHELL_DIR/dircolors" && -n "$_dircolors_bin" ]]; then
  _dircolors_cache="$DOTFILES_CACHE_DIR/dircolors.sh"
  if [[ ! -s "$_dircolors_cache" || "$SHELL_DIR/dircolors" -nt "$_dircolors_cache" ]]; then
    "$_dircolors_bin" "$SHELL_DIR/dircolors" > "$_dircolors_cache"
  fi
  source "$_dircolors_cache"
  unset _dircolors_cache
fi
unset _dircolors_bin

fi  # _dotfiles_full (ls colors, dircolors)

# ---------- dev dependency sanity ----------
# pipx: use mise's latest python (brew's lacks pyexpat on macOS 26). Path check,
# not a `mise` spawn. Inherited values are kept only if they still exist.
if [ ! -x "${PIPX_DEFAULT_PYTHON:-}" ]; then
  unset PIPX_DEFAULT_PYTHON
  _mise_py="$_dotfiles_mise_dir/installs/python/latest/bin/python3"
  [ -x "$_mise_py" ] && export PIPX_DEFAULT_PYTHON="$_mise_py"
  unset _mise_py
fi

# Cached direnv hook (saves ~7ms), keyed on the binary's mtime. The hook bakes in
# direnv's real path (mise's stable latest/ link), so upgrades keep working.
if [ -n "$_dotfiles_full" ] && command -v direnv >/dev/null 2>&1; then
  _direnv_shell=""
  [[ -n "${ZSH_VERSION:-}" ]] && _direnv_shell="zsh"
  [[ -n "${BASH_VERSION:-}" ]] && _direnv_shell="bash"
  if [[ -n "$_direnv_shell" ]]; then
    _direnv_bin="$(command -v direnv)"
    _direnv_cache="$DOTFILES_CACHE_DIR/direnv-hook.$_direnv_shell.sh"
    if [[ ! -s "$_direnv_cache" || "$_direnv_bin" -nt "$_direnv_cache" ]]; then
      direnv hook "$_direnv_shell" > "$_direnv_cache"
    fi
    source "$_direnv_cache"
    unset _direnv_bin _direnv_cache
  fi
  unset _direnv_shell
fi

unset _dotfiles_full
