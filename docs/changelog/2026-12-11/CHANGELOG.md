# Changelog - 2026-12-11

Work after the [2026-12-09 changelog](../2026-12-09/CHANGELOG.md) (e4b4c4a), from
dd6c03f to b37b0fd. None of it came from BACKLOG items.

## Shell startup

| Change | Commits |
|--------|---------|
| `common.sh` restructured: load mode first, `local.sh` sourced before the defaults, aliases and dircolors only in interactive/login shells; GOPATH, cargo/rustup and chruby dropped | dc8a07e, 7af1e17, 14e2d40, 4c9a120 |
| History sizes come only from `local.sh` | 1b9d309, 4b3923d |
| `common.sh` stays POSIX; the pipx Python pin is gone | 6d41c10 |
| Script mode returns early from `common.sh`: PATH, exports and Doppler helpers only | 886979a |
| `doppler-secrets.sh` sourced after the PATH hoist, so it finds doppler and jq | bd16981 |
| `_dotfiles_cache` shared by zshrc, bashrc and prompt.bash; bash's prompt colors and `fzf --bash` are cached | 221f781, b229bc6, d63a683, c35ece1 |
| `_dotfiles_expired` shared by the hourly refreshes | 76590a8 |
| `claude()` wrapper (`shell/claude.sh`) gets the GitHub token, `OTEL_EXPORTER_OTLP_*` and `META_EVAL_*`; none are exported to the shell. Background refreshes never run in scripts. `_dotfiles_cache` stays defined, so `source ~/.zshrc` works again | 45bd186 |
| macOS aliases gated on `$PLATFORM` | 709f2b1 |
| zshrc comments trimmed. The oh-my-zsh-style `plugins=()` list it added was removed later: nothing loads oh-my-zsh, so the list had no effect | 4ea9459 |

## Doppler

| Change | Commits |
|--------|---------|
| Project list cached in `$DOTFILES_CACHE_DIR` | 2ccdfb7 |
| `doppler_cache_has` resolves aliases, with a cache | 0fccb70 |
| `doppler_export_all` built on `doppler_export`; `doppler_get` has one default-return path; dead `SHELL_DIR` fallback dropped | 170549b, ca414b6, 91e706d |
| `dp` alias uses the Doppler defaults | 9b15177 |

## install.sh

| Change | Commits |
|--------|---------|
| `DOTFILES_DIR` normalized; malformed `symlinks.conf` rows rejected | 76a44bb |
| `detect_*` helpers documented as log-only | 203b796, 4f66917 |

## vim, tmux, git

| Change | Commits |
|--------|---------|
| nerdtree lazy-loaded | dd6c03f |
| Plugins regrouped; gutentags and indentLine added, vim-indent-guides replaced | aa55f8d |
| Startup error (E696), mapping whitespace, key-code lag and option cleanups | 5d2efdb |
| One autocmd group, regrouped sections, simpler ALE config | b37b0fd |
| tmux: passthrough and extended keys for Claude Code | 4c6fcd4 |
| git: colored one-line format for `lg` | d98550a |

## Aliases

| Change | Commits |
|--------|---------|
| `ip` alias for the en0 address; later limited to macOS, where it points at `localip` (on Linux, `ip` is iproute2) | 3e9aa61 |

## Docs

- 4a8eaef: prompt.bash cache documented.
- A staleness review brought `DATA_FLOW.md`, `README.md` and `CLAUDE.md` up to date
  with the changes above. It also removed four rows about other repos from the
  2026-03-14 changelog and set Serena's language to bash.
