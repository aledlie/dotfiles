# Dotfiles

Shell, git, vim and tmux configuration for macOS (primary) and Linux. Installing
symlinks files from this repo into `$HOME`; nothing is generated or copied.

## Installation

```bash
git clone git@github.com:aledlie/dotfiles.git ~/dotfiles   # any location works
cd ~/dotfiles
make install          # or ./install.sh
exec zsh              # start a fresh shell
```

- **Existing files are moved, not copied.** Before linking, `install.sh` moves each
  conflicting file into `~/.dotfiles.backup/<timestamp>-<pid>/`. Run `make backup`
  first if you also want a copy that leaves the originals in place.
- **Re-running is safe.** Links that already point into the repo are skipped.
- **Vim plugins are not in the repo.** The first time you open vim, it installs
  them (see [Vim plugins](#vim-plugins)).
- **The repo can live anywhere.** The shell works out its location from the
  symlinks. To install from somewhere else, run `DOTFILES_DIR=/path make install`.

### Vim plugins

vim-plug itself is committed (`vim/vim/autoload/plug.vim`); the plugins are not.
They install into `vim/plugin/` inside the repo, which is gitignored:

When vim starts and a plugin listed in `vim/vimrc` is missing (a fresh clone, or
a new `Plug` line), it runs `:PlugInstall` first, which needs the network. To
manage them by hand:

```bash
vim +PlugInstall +qall    # install anything missing
vim +PlugUpdate +qall     # update
vim +PlugClean +qall      # remove plugins no longer listed in vimrc
```

Some plugins need
outside tools: fzf.vim uses Homebrew's fzf when it is there, and otherwise
vim-plug downloads its own; tagbar needs universal-ctags; ALE runs whichever
linters are on PATH or in a project's `node_modules/.bin` (shellcheck, eslint,
prettier, `tsserver` from TypeScript 5).

### Per-machine settings

Put machine-specific settings in `~/.config/dotfiles/local.sh`. It lives outside
the repo, so no clone, `git clean` or `make clean` touches it. `common.sh` sources
it in every bash and zsh shell, scripts included, before setting its own
defaults. Keep it to plain `export` lines that parse in both shells, and no
secrets: every child process inherits them (see [Secrets](#secrets-doppler)).

```bash
mkdir -p ~/.config/dotfiles
echo 'export CODE_DIR="$HOME/src"' >> ~/.config/dotfiles/local.sh
```

`CODE_DIR` is the root of your project checkouts (default `~/Developer/code`).
The `cdcode` and other project aliases are built from it. A value
already in the environment is kept when the local file doesn't set it.

Git settings for one machine go in `~/.config/dotfiles/gitconfig.local`, which
`gitconfig` includes last, so it wins. Git credentials go to the macOS keychain
on macOS and to git's in-memory cache (15 minutes) elsewhere. For a lasting
store on Linux, replace the helper there; the empty line clears the default.
For example, with `git-credential-libsecret` installed:

```ini
[credential]
	helper =
	helper = libsecret
```

## Make targets

| Target             | What it does                                                        |
|--------------------|---------------------------------------------------------------------|
| `make install`     | Symlink everything in `symlinks.conf` into `$HOME`                  |
| `make backup`      | Copy the current `$HOME` files into a timestamped backup (non-destructive) |
| `make clean`       | Remove links that point into this repo, then restore files from the latest backup |
| `make test`        | `test-syntax` followed by `test-suite`                              |
| `make test-syntax` | `bash -n` / `zsh -n` over the shell files listed in the Makefile    |
| `make test-suite`  | Run every `tests/test-*.sh`                                         |
| `make lint`        | shellcheck (warnings and errors) over the bash files; not part of `make test` |

## Layout

```
symlinks.conf        Manifest: repo file → $HOME target (used by install.sh and the Makefile)
install.sh, Makefile
shell/
  common.sh          Shared bash/zsh setup: platform detection, PATH, exports, tool hooks
  aliases.sh         Aliases
  functions.sh       Shell functions
  otel.sh            OpenTelemetry defaults (exporter vars unexported; see claude.sh)
  claude.sh          claude() wrapper: passes the Claude-only env to that process alone
  doppler-secrets.sh Doppler cache and readers (bash + zsh)
  dircolors          LS_COLORS source
  bash/              bashrc, bash_profile, prompt.bash
  zsh/               zshenv (entry point), zshrc, zprofile, prompt.zsh,
                     doppler-secrets.zsh (zsh-only secret helpers)
git/                 gitconfig, vendored git-prompt.sh
vim/                 vimrc, vim/ (plugins installed by vim-plug into vim/plugin/, gitignored)
tmux/                tmux.conf
tests/               test-*.sh
docs/                DATA_FLOW.md, BACKLOG.md, CHANGELOG.md (index), changelog/<date>/,
                     reviews/
```

`symlinks.conf` lists every file that gets linked into `$HOME`. The prompt files are
not linked; the shell sources them directly from the repo.

## What you get

### Shell startup

- Login and interactive shells get everything: aliases, functions, prompt, and
  hooks for mise, direnv, zoxide and fzf. Non-interactive shells such as
  scripts and `zsh -c` get only PATH (mise shims included), exports and the Doppler
  helpers, so they start faster.
- Slow tool output (dircolors and the direnv, zoxide and fzf hooks) is
  cached in `~/.cache/dotfiles` and rebuilt when the tool or the file that sets it
  up changes. If the shell config looks stale, delete that directory.
- Node, Python and the other runtimes come from mise: shims on PATH in every shell,
  `mise activate` in interactive ones.

### Functions

`mkcd`, `extract` (any archive), `dirsize`, `findproc`, `backup` (makes a
timestamped copy of a file), `newbranch`, `git_current_branch`.

### Aliases

- Directory jumps: `..`, `...`, `....`, `.....`
- Network: `ips` (all addresses); on macOS `localip` / `ip` (en0 address) and
  `flush` (DNS cache)
- Platform-specific variants where macOS and Linux differ
- Git aliases (`st`, `co`, `br`, `ci`, `lg`, …) are defined in `gitconfig`

### Secrets (Doppler)

Secrets are never exported into the shell's environment. The cache fills the first
time a helper reads from it, not at shell start.

| Helper                           | Shell     | Purpose                                                   |
|----------------------------------|-----------|-----------------------------------------------------------|
| `with_secrets VAR[=KEY] -- cmd`  | zsh       | Run one command with the named secrets set. **Use this by default.** |
| `secret KEY`                     | zsh       | Print one value without exporting it                      |
| `doppler_get KEY`                | bash, zsh | Same for bash (bash 3.2: no cache, fetches each key)      |
| `doppler_export KEY…`            | zsh       | Export into the current shell. Avoid in zshrc: every child process inherits the value. |
| `doppler_export_all`             | zsh       | Export everything (backward-compatibility escape hatch)   |
| `doppler_copy_secret K SRC DST`  | zsh       | Copy a key between projects across dev/staging/production |
| `load_doppler_cache` / `unload_doppler_cache` | bash, zsh | Load or clear the cache                      |
| `doppler_cache_info` / `_has` / `_debug`      | bash, zsh | Inspect the cache                            |

Env var names can differ from Doppler key names (for example, `OTEL_API_KEY` maps
to `OBTOOL_API_KEY`). The mappings live in `_DOPPLER_SECRET_ALIASES` in
`shell/doppler-secrets.sh`.

## Dependencies

- **Required:** git, zsh or bash
- **Recommended:** vim, tmux, and on macOS Homebrew. Homebrew is found at
  `/opt/homebrew`, `/usr/local` or `/home/linuxbrew/.linuxbrew`.
- **Optional:** each one is used if it is installed and skipped if not
  - Doppler CLI and `jq` for secrets. The in-memory cache needs bash 4 or later;
    on macOS's `/bin/bash` 3.2, `doppler_get` fetches each key from Doppler instead.
  - mise (Node, Python and other language runtimes), direnv, zoxide, fzf (0.48 or later)
  - eza, used for `ls`, `l`, `ll`, `la` and `lt` when installed (otherwise plain `ls`)
  - GNU coreutils, for colored `ls` on macOS
  - On Linux, a clipboard tool for tmux copy mode: wl-copy (Wayland), xclip or
    xsel. Without one, tmux still sends the copy to the terminal (OSC 52).
  - [delta](https://github.com/dandavison/delta), the git pager and `git add -p`
    filter set in `gitconfig`. Without it git falls back to `less`.
  - shellcheck, for `make lint` and ALE in vim
  - universal-ctags (vim's tagbar); eslint, prettier and TypeScript 5 (ALE)

## More

- [`docs/DATA_FLOW.md`](docs/DATA_FLOW.md): install-time linking, shell startup
  order, and how secrets are accessed, with diagrams
- [`docs/BACKLOG.md`](docs/BACKLOG.md): open work
- [`CLAUDE.md`](CLAUDE.md): conventions for changing this repo
