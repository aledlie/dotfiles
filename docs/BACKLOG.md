# Project Backlog

## Open Items

### Medium (P3)

- **Test the Linux paths on a Linux machine** — the 2026-12-08 review is fully
  fixed, but items 8–10 (git credential helper, tmux clipboard, Homebrew and
  chruby lookup) were only exercised on macOS with stand-in tools.

### Low (P4)

- **Lazy-load heavy vim plugins** — nerdtree, tagbar, fzf.vim, and ale load
  eagerly at startup; vim-plug supports `{ 'on': ... }` lazy loading. Review
  finding that was cut by the 15-finding cap in the 2026-07-13 review.
