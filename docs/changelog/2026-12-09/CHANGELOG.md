# Changelog - 2026-12-09

All 28 findings from the [2026-12-08 review](../../reviews/2026-12-08.md) fixed.
Items 8–10 (Linux portability) were tested on macOS only, with stand-in tools;
BACKLOG tracks a test on Linux.

## High

| ID | Title | Resolution |
|----|-------|-----------|
| 1 | Interactive zsh exports secrets to every child process | fixed in dd73b2c: exports removed; `claude()` wrapper and `with_secrets VAR -- cmd` scope secrets to one command. |
| 2 | Missing Doppler exports secrets as empty strings | fixed in dd73b2c: a missing or empty secret stays unset. |
| 3 | `PIPX_DEFAULT_PYTHON` names a pyenv interpreter that may not exist | fixed in ac62593: resolved from mise, unset when missing. |
| 4 | `doppler_get` always returns its default on `/bin/bash` 3.2 | fixed in b37f4a7: fetches each key directly when there is no cache. |
| 5 | Navigator keys taken from non-vim programs | fixed in f686e3d: root `C-h/j/k/l` bindings removed from tmux. |

## Broken or misleading paths

| ID | Title | Resolution |
|----|-------|-----------|
| 6 | `reports` alias points at a missing directory | fixed in 9d092b3: removed. |
| 7 | `code` alias shadows the VS Code CLI | fixed in 9d092b3: renamed `cdcode`. |

## Linux portability

| ID | Title | Resolution |
|----|-------|-----------|
| 8 | gitconfig hard-codes `osxkeychain` | fixed in 85eec94: system helpers cleared, then osxkeychain on macOS and git's cache elsewhere; `~/.config/dotfiles/gitconfig.local` included last. |
| 9 | tmux copies with `pbcopy` | fixed in 85eec94: `copy-command` picks pbcopy, wl-copy, xclip or xsel. |
| 10 | Homebrew-only paths | fixed in 85eec94: brew probed at `/opt/homebrew`, `/usr/local` and Linuxbrew; chruby and vim's fzf follow `$HOMEBREW_PREFIX`. |

## vim

| ID | Title | Resolution |
|----|-------|-----------|
| 11 | Possibly unused plugins | fixed in 3979bbb and 77ac90a: Ruby, augment, vim-slim, vim-bundler and vim-cucumber dropped. |
| 12 | Unused colour schemes | fixed in 3979bbb: commented out. |
| 13 | ALE has little to run | fixed outside the repo (eslint, prettier, TypeScript 5 as mise tools); recorded in 9c70c39. |
| 14 | snipmate has no snippets | fixed in 97953fe: `honza/vim-snippets` added. |
| 15 | `<leader>bd` aborts with a single tab | fixed in 0b1d984: `tabclose` guarded by `tabpagenr("$") > 1`, `<leader>tc` too. The first fix (9d092b3, `silent!`) did not work on Vim 9.2. |
| 16 | Recursive mappings | fixed in ab6b101: `noremap` variants, except the `<Plug>` and `<D-j>`/`<D-k>` mappings. |
| 17 | Stale colour-scheme comment | fixed in 3979bbb: removed. |
| 18 | Fresh clone has no plugins | fixed in ab6b101: `VimEnter` runs `PlugInstall --sync` when a plugin is missing. |

## tmux

| ID | Title | Resolution |
|----|-------|-----------|
| 19 | Contradictory clipboard setup | fixed in d8010bd: `reattach-to-user-namespace` removed. |
| 20 | Obsolete wheel bindings | fixed in d8010bd: removed. |
| 21 | Duplicate RGB entries on reload | fixed in 9d092b3: appended once per server. |

## Minor

| ID | Title | Resolution |
|----|-------|-----------|
| 22 | `CORRECT_ALL` corrects filename arguments | fixed in 7732072: `CORRECT`. |
| 23 | Sentry completion re-runs `compinit` | fixed in 017f221: one `compinit`, guarded `compdef`. |
| 24 | `_path_prepend` misses adjacent duplicates | fixed in 017f221: loops until none is left. |
| 25 | `doppler_cache_debug` skips loading the cache | fixed in 9d092b3: loads it first. |
| 26 | `make help` omits test targets | fixed in 07574a6. |
| 27 | No `make lint` target | fixed in fa12a58: shellcheck at warning level, `.shellcheckrc`. |
| 28 | README misses delta, `CODE_DIR` and vim plugin setup | fixed in 711553e. |

## Also added

- 9ddf7dd: per-machine overrides in `~/.config/dotfiles/local.sh`, with tests.
- Lazy-loaded nerdtree (BACKLOG P4): about 3 ms of a 20 ms vim startup, now
  loaded on its commands or when vim opens a directory. tagbar, fzf.vim and ALE
  measured under 0.4 ms each and stay eager; ALE must, to lint files as they open.
- 43b17e3, 9ad34d8, 5535823: tmux pane resizing, vim split equalizing and diff wrap, prettier as an ALE fixer.
