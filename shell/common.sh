# Common shell configuration shared between bash and zsh

# Validate required environment
[[ -n "$DOTFILES_DIR" ]] || { printf '[dotfiles] DOTFILES_DIR is unset\n' >&2; return 1; }
[[ -n "$SHELL_DIR" ]] || { printf '[dotfiles] SHELL_DIR is unset\n' >&2; return 1; }

# ---------- platform detection ----------
case "$OSTYPE" in
  darwin*)  export PLATFORM="macos"  ;;
  linux*)   export PLATFORM="linux"  ;;
  *)        export PLATFORM="$OSTYPE" ;;
esac

# ---------- load mode ----------
# zsh sources this file from zshenv, i.e. for EVERY zsh — scripts and `zsh -c`
# included — and zsh expands aliases in scripts, so `ls`/`cat`/`code` used to
# change meaning inside them. Interactive and login shells get the full setup;
# any other shell gets only the environment (PATH, exports and the Doppler
# helpers) and skips aliases, prompt support, shell functions and the
# direnv/chruby hooks. This is the same interactive-or-login rule
# bash/bashrc applies before sourcing this file at all.
# Set DOTFILES_FULL_INIT=1 before sourcing to force the full setup (the tests do).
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
# Optional, outside the repo, sourced in every shell (scripts too) before the
# defaults below, so it can set CODE_DIR and friends. Must parse in bash and zsh.
# Plain exports only: no secrets (every child process inherits them).
# DOTFILES_LOCAL names another file; the tests use it.
_dotfiles_local="${DOTFILES_LOCAL:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/local.sh}"
[[ -f "$_dotfiles_local" ]] && source "$_dotfiles_local"
unset _dotfiles_local

# ---------- PATH ----------
# Laid down here, before everything below that resolves a tool through PATH: the
# GNU-ls probe, dircolors and direnv all do. bash/bash_profile used to
# hoist Homebrew itself for exactly that reason, before sourcing bashrc; doing it
# here instead means bash and zsh share one implementation rather than two.

# Prepend to PATH, forcing position: an entry already present is MOVED to the
# front rather than skipped.
#
# The previous guard only tested presence, so it could add a directory but never
# reposition one. That made it unable to survive macOS login shells: this file is
# sourced from zshenv, and /etc/zprofile's path_helper runs afterwards and hoists
# /etc/paths to the front, demoting every entry below. Re-running the old helper
# was a no-op — the entries were still *present* — so .local/bin, .cargo/bin,
# $GOPATH/bin and .pub-cache/bin all sat below /usr/bin, and only pyenv was
# rescued (by a separate `pyenv init` re-eval in zsh/zshrc).
_path_prepend() {
  [ -d "$1" ] || return 0
  PATH=":$PATH:"
  # Loop: one pass can't catch adjacent copies (":a:a:" shares the middle colon).
  while [[ "$PATH" == *":$1:"* ]]; do PATH="${PATH//":$1:"/:}"; done
  PATH="${PATH#:}"
  PATH="${PATH%:}"
  export PATH="$1:$PATH"
}

# Every PATH entry this repo owns, in ASCENDING priority — _path_prepend puts the
# last call at the front. Grouped so macOS login shells can re-run the whole set
# after path_helper; see the call in zsh/zprofile.
_dotfiles_hoist_path() {
  _path_prepend "$HOME/.local/bin"
  _path_prepend "$HOME/.pub-cache/bin"
  _path_prepend "$HOME/.cargo/bin"
  _path_prepend "$GOPATH/bin"
  # Homebrew. `brew shellenv` sets HOMEBREW_PREFIX/MANPATH/INFOPATH/fpath as well
  # as PATH, so it is evaluated rather than hand-prepended — but it spawns brew and
  # costs ~71ms, and this function is deliberately re-run on macOS login shells.
  # So: evaluate once, then reposition the bin dirs cheaply on every later call.
  # Must precede the mise shims below — brew ships its own python3, and this
  # machine needs mise-built interpreters (brew's are broken by the libexpat ABI
  # on macOS 26).
  # Probed in order: Apple silicon, Intel macOS, Linuxbrew. The first found wins.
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
  # mise shims: every mise tool (python, node, go, ...) in every shell, scripts
  # and `zsh -c` included. Interactive shells also run `mise activate` (zshrc,
  # bashrc), which puts the real install dirs ahead of these, so the shims only
  # serve shells that never activate.
  _path_prepend "$_dotfiles_mise_dir/shims"
}

export RUSTUP_HOME="$HOME/.rustup"
export CARGO_HOME="$HOME/.cargo"
# Root of local project checkouts. Override per machine in the local file above
# (or the environment); aliases.sh and GOPATH both derive from it.
export CODE_DIR="${CODE_DIR:-$HOME/Developer/code}"
export GOPATH="$CODE_DIR/go"
# mise's data dir, as mise itself resolves it. Not exported: mise reads
# MISE_DATA_DIR, and this only mirrors it.
_dotfiles_mise_dir="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"

_dotfiles_hoist_path

# ---------- otel config ----------
[[ -f "$SHELL_DIR/otel.sh" ]] && source "$SHELL_DIR/otel.sh"

# ---------- Sentry ----------
export SENTRY_DISPLAY_NAME="integrity"
export SENTRY_ORG_SLUG="integrity-jq"

# ---------- shell quality-of-life ----------
export LANG="${LANG:-en_US.UTF-8}"
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-$EDITOR}"
export HISTSIZE=50000
export HISTFILESIZE=100000
export SAVEHIST=50000

# Cache dir for expensive shell-init evaluations (dircolors, direnv hook, tput).
export DOTFILES_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
[[ -d "$DOTFILES_CACHE_DIR" ]] || mkdir -p "$DOTFILES_CACHE_DIR"

# Interactive/login only from here to the end of the git-prompt block (see
# "load mode" above).
if [ -n "$_dotfiles_full" ]; then

# Enable color support for GNU ls if available (-d . so the probe never
# lists a large working directory at shell start)
if ls --color=auto -d . >/dev/null 2>&1; then
  alias _plain_ls='ls --color=auto'
else
  alias _plain_ls='ls -G'
fi

# Load dircolors if available (GNU coreutils, not on macOS by default).
# Cache the eval output; regenerate when the source file changes.
#
# Accept the g-prefixed name too. Homebrew's coreutils installs GNU tools as
# gdircolors/gls and only exposes the unprefixed names through a gnubin shim dir
# that is deliberately not on PATH (it would shadow every BSD counterpart). So
# `command -v dircolors` alone never matched on this machine and the whole block
# was skipped in silence — LS_COLORS went unset, and this repo's dircolors file
# had no effect on eza, which is what `ls` actually resolves to (see aliases.sh).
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

# helpful aliases & colors
[[ -f "$SHELL_DIR/aliases.sh" ]] && source "$SHELL_DIR/aliases.sh"

# Load git prompt if available
[[ -f "$DOTFILES_DIR/git/git-prompt.sh" ]] && {
  source "$DOTFILES_DIR/git/git-prompt.sh"
  export GIT_PS1_SHOWDIRTYSTATE=1
  export GIT_PS1_SHOWSTASHSTATE=1
  export GIT_PS1_SHOWUNTRACKEDFILES=1
  export GIT_PS1_SHOWUPSTREAM="auto"
}

fi  # _dotfiles_full (ls colors, dircolors, aliases, git prompt)

# ---------- dev dependency sanity ----------

# chruby configuration - auto-switch Ruby versions (interactive/login shells
# with a terminal only). Homebrew's copy first, then chruby's own `make install`
# location (/usr/local/share/chruby), which is where Linux installs usually put it.
if [ -n "$_dotfiles_full" ] && [[ -t 0 ]]; then
  for _chruby_dir in ${HOMEBREW_PREFIX:+"$HOMEBREW_PREFIX/opt/chruby/share/chruby"} /usr/local/share/chruby; do
    if [[ -f "$_chruby_dir/chruby.sh" ]]; then
      source "$_chruby_dir/chruby.sh"
      [[ -f "$_chruby_dir/auto.sh" ]] && source "$_chruby_dir/auto.sh"
      break
    fi
  done
  unset _chruby_dir
fi


# pipx builds venvs on this interpreter unless given --python. Its own default is
# the python it runs on, which is Homebrew's when pipx came from brew — and that
# one fails to import pyexpat on macOS 26. Point it at mise's newest installed
# python through mise's `latest` symlink: a path check, not a `mise` spawn (that
# would cost every shell ~12ms, and `mise where` depends on the current dir).
# Left unset when there is no such python, so pipx falls back to its default
# instead of failing on a missing interpreter. A value exported earlier wins only
# if it exists, so a stale one inherited from a parent shell doesn't stick.
if [ ! -x "${PIPX_DEFAULT_PYTHON:-}" ]; then
  unset PIPX_DEFAULT_PYTHON
  _mise_py="$_dotfiles_mise_dir/installs/python/latest/bin/python3"
  [ -x "$_mise_py" ] && export PIPX_DEFAULT_PYTHON="$_mise_py"
  unset _mise_py
fi

# direnv hook, cached like dircolors above — `direnv hook <shell>` spawns direnv
# (~7ms) to emit text that only changes when direnv itself does. Keyed on the
# binary's mtime.
#
# The generated hook hard-codes the absolute path of the direnv that produced it,
# so a cache built against a different install would keep calling the old one.
# When direnv comes from mise, `command -v` finds its shim, but direnv bakes in
# its own real path — mise's stable installs/direnv/latest/direnv — so upgrades
# keep working. If a second install ever appears on PATH, key the cache on the
# resolved path rather than just its mtime.
# The hook runs from the prompt, so only interactive/login shells install it.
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


# _path_prepend and _dotfiles_hoist_path deliberately stay defined. They used to
# be unset here as hygiene, which left every later PATH repair to hand-roll its
# own mechanism — zsh/zshrc grew three (a pmk filter using zsh array syntax, a
# `pyenv init` re-eval, a `brew shellenv` block) for one job. Keeping the helper
# available is what lets zsh/zprofile re-run the same ordering after path_helper
# instead of reimplementing it.

# Doppler helpers load in every shell: zsh scripts call `secret` and
# `_doppler_ensure_cache` directly, and sourcing fetches nothing.
[[ -f "$SHELL_DIR/doppler-secrets.sh" ]] && source "$SHELL_DIR/doppler-secrets.sh"
# Interactive helpers (mkcd, extract, backup, ...) — kept out of scripts so a
# function can't shadow a same-named command there.
if [ -n "$_dotfiles_full" ] && [[ -f "$SHELL_DIR/functions.sh" ]]; then
  source "$SHELL_DIR/functions.sh"
fi
unset _dotfiles_full
