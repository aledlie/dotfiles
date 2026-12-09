# Project Backlog

## Open Items

### High (P2)

- **Work through the 2026-12-08 review findings** — 4 open items in
  [`reviews/2026-12-08.md`](reviews/2026-12-08.md) (24 of 28 fixed 2026-12-09):
  Linux portability (osxkeychain, pbcopy, `/opt/homebrew` paths) and possibly
  unused vim plugins.

### Low (P4)

- **Lazy-load heavy vim plugins** — nerdtree, tagbar, fzf.vim, and ale load
  eagerly at startup; vim-plug supports `{ 'on': ... }` lazy loading. Review
  finding that was cut by the 15-finding cap in the 2026-07-13 review.
