# Dotfiles

Shell dotfiles for macOS/Linux. Managed via symlinks — `install.sh` creates
`$HOME` symlinks pointing into this repo; no files are generated at install time.

## Commands

```bash
make install      # Symlink dotfiles into $HOME
make backup       # Non-destructive snapshot of current $HOME files (cp, not mv)
make clean        # Remove repo symlinks, restore from most recent backup
make test         # Run syntax checks + test suite
make test-syntax  # bash -n / zsh -n over a hardcoded file list (see Testing)
make test-suite   # Run tests/test-*.sh
make lint         # shellcheck (warning+) over the bash files; config in .shellcheckrc
```

## Architecture

```
symlinks.conf        # Manifest: repo source → $HOME target (shared by install.sh + Makefile)
shell/zsh/zshenv     # Entry point for zsh — resolves DOTFILES_DIR via :A symlink trick
shell/zsh/zshrc      # Interactive zsh — sources prompt.zsh, completions, mise activate
shell/bash/bashrc    # Entry point for bash — sets DOTFILES_DIR, sources common.sh
shell/common.sh      # Load mode, local.sh, platform/env, PATH, doppler/otel; then (full mode only)
                     # functions/aliases, git-prompt, dircolors, direnv, claude.sh, hourly refreshes
shell/otel.sh        # OTEL defaults; OTEL_EXPORTER_OTLP_* set but NOT exported (sourced from common.sh)
shell/claude.sh      # claude() wrapper (bash+zsh): token, OTEL_EXPORTER_*, META_EVAL_* for claude only
shell/aliases.sh     # All shell aliases
shell/functions.sh   # All shell functions
shell/doppler-secrets.{sh,zsh}  # Secrets via Doppler (sourced from common.sh)
shell/{zsh/prompt.zsh,bash/prompt.bash}  # Prompts — sourced from repo, NOT symlinked
git/{gitconfig,git-prompt.sh}   # gitconfig symlinks; git-prompt.sh sourced by common.sh
vim/{vimrc,vim/}     # → ~/.vimrc, ~/.vim; vim/plugin/ is gitignored (vim-plug)
tmux/tmux.conf       # → ~/.tmux.conf
tests/test-*.sh      # Suite run by make test-suite
docs/                # DATA_FLOW.md, BACKLOG.md, CHANGELOG.md index, changelog/<date>/, reviews/
```

## Data Flow

See [`docs/DATA_FLOW.md`](docs/DATA_FLOW.md) for install-time symlinking, shell
startup, and runtime secret access. Conventions that follow from it are below.

## Key Conventions

- `DOTFILES_DIR` is self-resolving: zshenv derives it from the symlink target via
  `${${(%):-%x}:A}`; bashrc via `readlink`. Override with `DOTFILES_DIR=/path make install`.
- Per-machine overrides go in `~/.config/dotfiles/local.sh` (outside the repo;
  `DOTFILES_LOCAL` names another file). `common.sh` sources it in every shell,
  before its defaults, so `CODE_DIR` and similar `${VAR:-default}` exports pick it up.
  Git's equivalent is `~/.config/dotfiles/gitconfig.local`, included last by `gitconfig`.
- `symlinks.conf` is the single source of truth for `$HOME` symlinks — but not every
  repo file is symlinked: prompt files (`shell/*/prompt.*`, `git/git-prompt.sh`) are
  sourced directly from the repo via `$SHELL_DIR`/`$DOTFILES_DIR`, so they have no row.
- `symlinks.conf` targets may be nested (e.g. `.config/foo/bar`): install creates the
  parent dirs, and backups keep the relative path so `make clean` restores in place.
- `make backup` uses `cp -RP` (non-destructive); `install.sh backup_file` uses `mv -f`
  (destructive, to make room for symlinks). Both skip symlinks already pointing into repo.
- `make clean` only removes symlinks whose `readlink` resolves into `$DOTFILES_DIR` —
  safe to run on partially-installed systems.
- `common.sh` loads aliases, functions and tool hooks only in interactive/login shells;
  scripts get PATH, exports and Doppler helpers. Tests force full mode with `DOTFILES_FULL_INIT=1`.
- zsh-only secret helpers (`secret`, `doppler_export`, `with_secrets`) live in
  `shell/zsh/doppler-secrets.zsh`; bash gets only the cache/getter helpers from
  `shell/doppler-secrets.sh`.
- Never `export` a secret from zshrc: every child process would inherit it. Scope it
  to the tool with `with_secrets VAR -- cmd`, or a wrapper like `claude()` in shell/claude.sh.
  The same goes for env that other programs also read (OTEL_EXPORTER_OTLP_*).
- Nothing outside common.sh's interactive section may start a background job or touch the
  network: zshenv runs it for every zsh script. Hourly refreshes are called from there.
- `_dotfiles_cache` and `_dotfiles_expired` stay defined after startup, so `source ~/.zshrc` works.
- Generated caches live outside the repo in `$DOTFILES_CACHE_DIR`
  (`~/.cache/dotfiles`): `dircolors.sh`, `direnv-hook.*.sh`, `zoxide-init.zsh`,
  `fzf-init.{zsh,bash}`, tput colors. Regenerated
  when the source file is newer — stale-cache bugs look like stale shell config.
  `doppler-projects.txt` (the `DOPPLER_PROJECT_*` list) lives there too, but is
  refreshed in the background when over an hour old.
- `vim/plugin/` is gitignored and managed solely by vim-plug (`plug#begin` points at it).
  A fresh clone has none; vimrc's `VimEnter` autocmd runs `PlugInstall --sync` when any is missing.

## Testing

Tests live in `tests/test-*.sh`. Add new test files with that prefix; `make test-suite`
picks them up automatically. Syntax checks run first via `make test-syntax`.
Run one file directly: `bash tests/test-symlinks.sh`.

**`make test-syntax` reads a hardcoded file list in the Makefile, not a glob** — a new
shell file gets no syntax coverage until it is added there. (`git/git-prompt.sh` is
excluded on purpose: vendored upstream.) `make lint` reads `LINT_FILES` in the
Makefile, a separate list; zsh files get no shellcheck (it has no zsh support).
`make lint` is not part of `make test`.
