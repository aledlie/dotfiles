# Data Flow

Single reference for how these dotfiles move from repo to running shell:
a high-level overview, then the step-by-step detail.

## Overview

### Install time

```
symlinks.conf ──▶ install.sh / make install ──▶ $HOME symlinks
   (manifest)         (reads each row)            (source → target)
```

1. Resolve `DOTFILES_DIR` from the script location (symlink-resolved `pwd -P`).
2. Read `symlinks.conf`; for each `source → target` row, skip it if already linked,
   otherwise move any existing `$HOME` file into the backup directory, then symlink
   `$HOME/target → $DOTFILES_DIR/source`.
3. No files are generated — repo files are linked in place.

### Shell startup

```
new shell
   │
   ├─ entry point (~/.zshenv | ~/.bashrc)   # symlink into repo
   │     resolves DOTFILES_DIR + SHELL_DIR
   │     │
   │     └─ source common.sh                # shared setup
   │           platform detect ($PLATFORM) → local.sh → PATH → OTEL/Sentry env → cache dir →
   │           aliases → tool init (direnv) → doppler-secrets → functions
   │
   └─ zsh only: zprofile (login) + zshrc (interactive)
         zprofile: re-hoist PATH after macOS path_helper
         zshrc: completion, history, prompt; claude() wrapper (GitHub token, claude only)
```

### Secret access (runtime)

```
secret NAME ──▶ _doppler_ensure_cache ──(first read only)──▶ load_doppler_cache ──▶ Doppler
                     │                                                                 │
                     └──────────── read ◀──── DOPPLER_CACHE (in memory) ◀──────────────┘
```

doppler-secrets.sh only defines helpers at shell start; it makes no network
call. The first read by `secret`/`doppler_get` (via `_doppler_ensure_cache`)
fetches the default project/config into the in-memory `DOPPLER_CACHE`, and later
reads hit that cache. Secrets are never written to disk or committed.
No secret is exported at shell start. A tool that needs one in its environment
gets it for one run: `with_secrets VAR[=KEY] -- cmd` (zsh) exports inside a
subshell and leaves a missing or empty secret unset; `claude` is wrapped the same
way for the github MCP plugin's `GITHUB_PERSONAL_ACCESS_TOKEN`.
(`load_doppler_cache` needs bash 4+ for associative arrays. On macOS's
`/bin/bash` 3.2 there is no cache: `doppler_get` and `doppler_cache_has` run
`doppler secrets get` for each key instead, one network call per read.)

## Install time (detailed)

```
install.sh execution:
  │
  ├─ Detect shell / arch / OS (informational log only; uname -m, uname -s)
  │
  └─ Create symlinks — the rows of symlinks.conf, the single source of truth.
     Rows already linked into the repo are skipped; an existing file is MOVED
     (mv -f) into ~/.dotfiles.backup/<timestamp>-<pid>/<target>, a directory
     created only when something needs backing up:
     ├─ shell/zsh/zshenv → ~/.zshenv
     ├─ shell/zsh/zshrc → ~/.zshrc
     ├─ shell/zsh/zprofile → ~/.zprofile
     ├─ shell/bash/bashrc → ~/.bashrc
     ├─ shell/bash/bash_profile → ~/.bash_profile
     ├─ shell/dircolors → ~/.dircolors
     ├─ git/gitconfig → ~/.gitconfig
     ├─ vim/vimrc → ~/.vimrc
     ├─ vim/vim → ~/.vim
     └─ tmux/tmux.conf → ~/.tmux.conf

Prompt files (shell/zsh/prompt.zsh, shell/bash/prompt.bash) are NOT symlinked —
they are sourced directly from the repo via $SHELL_DIR, so they need no $HOME
symlink.

The script generates no files. Each shell bootstraps from its symlinked repo
file — `shell/zsh/zshenv` (zsh) and `shell/bash/bashrc` (bash) — which set
DOTFILES_DIR/SHELL_DIR and source common.sh (which sets $PLATFORM). Machine
arch/OS detection (detect_arch/detect_ostype) lives in install.sh and runs at
install time only. Values using $HOME/$USER are computed on each shell start,
not baked in.
```

## Shell startup (detailed)

### Zsh (all invocations)

```
Terminal starts → exec zsh
  │
  ├─ .zshenv → symlink to shell/zsh/zshenv (ALWAYS, every invocation)
  │  │
  │  ├─ export DOTFILES_DIR   (resolved from this file's own symlink;
  │  │                         falls back to ~/dotfiles if copied)
  │  ├─ export SHELL_DIR="$DOTFILES_DIR/shell"
  │  │
  │  └─ source shell/common.sh
  │     │
  │     ├─ Detect $PLATFORM (macos/linux, from $OSTYPE)
  │     ├─ Pick load mode: full for interactive or login shells (or
  │     │    DOTFILES_FULL_INIT=1), environment-only otherwise. Steps marked
  │     │    [full] below are skipped in scripts and `zsh -c`
  │     ├─ Source ~/.config/dotfiles/local.sh if present (per-machine
  │     │    overrides such as CODE_DIR; outside the repo; DOTFILES_LOCAL renames it)
  │     ├─ _dotfiles_hoist_path: prepend ~/.local/bin, pub-cache, cargo, GOPATH,
  │     │    Homebrew (`brew shellenv` from /opt/homebrew, /usr/local or
  │     │    Linuxbrew, first found; shared by bash and zsh), mise shims
  │     ├─ Source otel.sh → export OTEL vars (CONFIG_DIR, PROTOCOL, COMPRESSION,
  │     │    TIMEOUT, ENDPOINT default) + OBTOOL_API_URL; interactive shells sync
  │     │    the OBTOOL API key at most once an hour
  │     ├─ Export Sentry org settings
  │     ├─ Export shell quality-of-life (LANG, EDITOR, VISUAL, HISTSIZE, SAVEHIST)
  │     ├─ Create $DOTFILES_CACHE_DIR (~/.cache/dotfiles)
  │     ├─ [full] Setup ls colors (with file existence guard)
  │     ├─ [full] Load dircolors (with file existence guard)
  │     ├─ [full] Source aliases.sh (with file existence guard)
  │     ├─ [full] Source git-prompt.sh with git settings (with file existence guard)
  │     ├─ [full] Configure chruby (auto-switch, needs a terminal; from
  │     │    $HOMEBREW_PREFIX or /usr/local/share/chruby)
  │     ├─ [full] Setup direnv hook
  │     ├─ Source doppler-secrets.sh → exports Doppler project names and
  │     │    defines helpers; secrets are fetched lazily on first read
  │     └─ [full] Source functions.sh (with file existence guard)
  │
  ├─ .zprofile (login shells only)
  │  └─ _dotfiles_hoist_path again: /etc/zprofile's path_helper has just pushed
  │     /etc/paths to the front, demoting the entries zshenv laid down
  │
  ├─ .zshrc (interactive shells only)
  │  │
  │  ├─ Zsh options (AUTO_CD, CORRECT, AUTO_LIST, HIST_*, etc.)
  │  ├─ Setup completions (compinit; full audit at most once per 24h)
  │  ├─ Source dart-cli-completion
  │  ├─ Source $SHELL_DIR/zsh/prompt.zsh (custom prompt with git info; from repo)
  │  ├─ Define claude() wrapper: GITHUB_PERSONAL_ACCESS_TOKEN for that process only
  │  ├─ typeset -U path (dedupe PATH)
  │  ├─ zoxide / fzf init (cached), mise activate
  │  └─ Add ~/.local/share/zsh/site-functions to fpath (sentry completion)
  │
  └─ Shell ready
```

### Bash (interactive or login shells)

```
Terminal starts → exec bash -l
  │
  ├─ .bash_profile (login shells only) → symlink to shell/bash/bash_profile
  │  │
  │  └─ source ~/.bashrc   (so login shells get the bootstrap below; Homebrew
  │                         PATH now comes from common.sh, not here)
  │
  ├─ .bashrc → symlink to shell/bash/bashrc (interactive + sourced by .bash_profile)
  │  │
  │  ├─ Return early unless interactive or login (skips `ssh host cmd`)
  │  ├─ export DOTFILES_DIR   (resolved from this file's own symlink;
  │  │                         falls back to ~/dotfiles if copied)
  │  ├─ export SHELL_DIR="$DOTFILES_DIR/shell"
  │  ├─ Bash options (histappend, checkwinsize, cdspell, etc.)
  │  ├─ source shell/common.sh   (same as Zsh common.sh setup above; must
  │  │                            precede prompt.bash, which reads DOTFILES_CACHE_DIR)
  │  ├─ Source $DOTFILES_DIR/shell/bash/prompt.bash (custom prompt; from repo)
  │  ├─ eval "$(fzf --bash)" (fuzzy finder)
  │  └─ eval "$(mise activate bash)" (real tool dirs ahead of the shims)
  │
  └─ Shell ready
```

**Key insights:**
- **No generated files:** Both shells bootstrap from their symlinked repo files (`shell/zsh/zshenv`, `shell/bash/bashrc`); install.sh only creates symlinks
- **Zsh:** PATH, exports and Doppler helpers available everywhere (scripts, cron, login, interactive) via `.zshenv`; aliases, shell functions and tool hooks only in interactive or login shells, so they never change what a command means inside a script
- **Bash:** Bootstrap lives in `.bashrc`; login shells pick it up because `.bash_profile` sources `.bashrc`. Non-interactive non-login bash still needs separate sourcing
- **Runtime values:** `$PLATFORM` (set by common.sh) and everything using `$HOME`/`$USER` are computed on each shell start, never baked in; machine arch/OS detection lives in install.sh (install-time only)
- **File guards:** All sourcing operations check file existence before loading, preventing errors during fresh installs
