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
   │           local.sh → platform → Sentry env → cache dir → PATH →
   │           doppler-secrets → OTEL → [full] functions, aliases, tool init (direnv),
   │           claude() wrapper, background refreshes
   │
   └─ zsh only: zprofile (login) + zshrc (interactive)
         zprofile: re-hoist PATH after macOS path_helper
         zshrc: completion, history, prompt, zoxide/fzf, mise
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
subshell and leaves a missing or empty secret unset. The `claude()` wrapper
(shell/claude.sh) works the same way: it passes the github MCP plugin's
`GITHUB_PERSONAL_ACCESS_TOKEN` (Doppler's `GITHUB_TOKEN`, else `gh auth token`),
plus the `OTEL_EXPORTER_OTLP_*` and `META_EVAL_*` settings, to that one process.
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
DOTFILES_DIR/SHELL_DIR and source common.sh (which sets $PLATFORM). install.sh's
detect_* helpers only print shell/arch/OS in its startup log. Values using $HOME/$USER are computed on each shell start,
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
  │     ├─ Pick load mode: full for interactive or login shells (or
  │     │    DOTFILES_FULL_INIT=1), environment-only otherwise. Steps marked
  │     │    [full] below are skipped in scripts and `zsh -c`
  │     ├─ Source ~/.config/dotfiles/local.sh if present (per-machine
  │     │    overrides; outside the repo; DOTFILES_LOCAL renames it), then
  │     │    default CODE_DIR
  │     ├─ Detect $PLATFORM (macos/linux; $OSTYPE, else uname)
  │     ├─ Export Sentry org settings (defaults; local.sh may override)
  │     ├─ Export shell quality-of-life (LANG, EDITOR, VISUAL; history sizes
  │     │    come only from local.sh)
  │     ├─ Create $DOTFILES_CACHE_DIR (~/.cache/dotfiles)
  │     ├─ _dotfiles_hoist_path: prepend ~/.local/bin, pub-cache,
  │     │    Homebrew (`brew shellenv` from /opt/homebrew, /usr/local or
  │     │    Linuxbrew, first found; shared by bash and zsh), mise shims
  │     ├─ Source doppler-secrets.sh (after the hoist, so doppler and jq are
  │     │    found) → exports Doppler project names from the cached list and
  │     │    defines helpers; secrets are fetched lazily on first read
  │     ├─ Source otel.sh → export OTEL_CONFIG_DIR + OBTOOL_API_URL; set (not
  │     │    export) the OTEL_EXPORTER_OTLP_* defaults, which only claude() passes on
  │     ├─ [full] Source functions.sh, aliases.sh
  │     ├─ [full] Source git-prompt.sh with git settings
  │     ├─ [full] Setup ls colors and load dircolors (cached)
  │     ├─ [full] Setup direnv hook (cached)
  │     ├─ [full] Source claude.sh → claude() wrapper: GitHub token, OTEL_EXPORTER_OTLP_*
  │     │    and META_EVAL_* exported to that one process only
  │     └─ [full] Background refreshes, at most hourly: Doppler project list;
  │          OBTOOL API key sync (interactive only). Scripts never start them
  │
  ├─ .zprofile (login shells only)
  │  └─ _dotfiles_hoist_path again: /etc/zprofile's path_helper has just pushed
  │     /etc/paths to the front, demoting the entries zshenv laid down
  │
  ├─ .zshrc (interactive shells only)
  │  │
  │  ├─ Zsh options (AUTO_CD, CORRECT, AUTO_LIST, HIST_*, etc.), HISTFILE,
  │  │    mail check off
  │  ├─ Add ~/.local/share/zsh/site-functions to fpath (before compinit)
  │  ├─ Setup completions (compinit; full audit at most once per 24h)
  │  ├─ Source dart-cli-completion
  │  ├─ Source $SHELL_DIR/zsh/prompt.zsh (custom prompt with git info; from repo)
  │  ├─ typeset -U path (dedupe PATH)
  │  ├─ zoxide / fzf init (cached), mise activate
  │  └─ sentry completion: guarded compdef (compinit -C misses a new _sentry)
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
  │  │                            precede prompt.bash, which uses its _dotfiles_cache)
  │  ├─ Source $SHELL_DIR/bash/prompt.bash (custom prompt; from repo)
  │  ├─ fzf key bindings (`fzf --bash`, cached with _dotfiles_cache)
  │  └─ eval "$(mise activate bash)" (real tool dirs ahead of the shims)
  │
  └─ Shell ready
```

**Key insights:**
- **No generated files:** Both shells bootstrap from their symlinked repo files (`shell/zsh/zshenv`, `shell/bash/bashrc`); install.sh only creates symlinks
- **Zsh:** PATH, exports and Doppler helpers available everywhere (scripts, cron, login, interactive) via `.zshenv`; aliases, shell functions and tool hooks only in interactive or login shells, so they never change what a command means inside a script
- **Bash:** Bootstrap lives in `.bashrc`; login shells pick it up because `.bash_profile` sources `.bashrc`. Non-interactive non-login bash still needs separate sourcing
- **Runtime values:** `$PLATFORM` (set by common.sh) and everything using `$HOME`/`$USER` are computed on each shell start, never baked in; install.sh's arch/OS detection only feeds its startup log
- **File guards:** All sourcing operations check file existence before loading, preventing errors during fresh installs
