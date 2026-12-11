# Convenience aliases (LS_COLORS set in common.sh via dircolors)

# ---------- eza / ls fallbacks ----------
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --icons --group-directories-first'
  alias l='eza --icons --group-directories-first -lh'
  alias ll='eza --icons --group-directories-first -lh'
  alias la='eza --icons --group-directories-first -lha'
  alias lt='eza --icons --group-directories-first --tree'
else
  if command ls --color=auto -d . >/dev/null 2>&1; then
    alias _plain_ls='ls --color=auto'
  else
    alias _plain_ls='ls -G'
  fi
  alias ls='_plain_ls'
  alias l='_plain_ls -lh'
  alias ll='_plain_ls -lh'
  alias la='_plain_ls -lha'
  # tree fallback: prefer tree, otherwise use find
  if command -v tree >/dev/null 2>&1; then
    alias lt='tree -C'
  else
    alias lt='find . -print'
  fi
fi

# ---------- bat / cat fallbacks ----------

# Resolve the bat binary once (Debian ships it as batcat); reused by fzf preview.
if command -v bat >/dev/null 2>&1; then
  _bat_cmd='bat'
elif command -v batcat >/dev/null 2>&1; then
  _bat_cmd='batcat'
  alias bat='batcat'
fi
# shellcheck disable=SC2139 # expand _bat_cmd now, on purpose
[[ -n "$_bat_cmd" ]] && alias cat="$_bat_cmd --paging=never"

# ---------- fzf ----------

if command -v fzf >/dev/null 2>&1; then
  # Better previews if bat/batcat is available
  if [[ -n "$_bat_cmd" ]]; then
    export FZF_DEFAULT_OPTS="--height=40% --layout=reverse --border --preview \"$_bat_cmd --style=numbers --color=always --line-range=:200 {}\""
  else
    export FZF_DEFAULT_OPTS='--height=40% --layout=reverse --border'
  fi

  # Fuzzy cd into subdirectories
  fcd() {
    local dir
    dir="$(find . -type d 2>/dev/null | fzf)" && cd "$dir" || return
  }

  # Fuzzy open file in editor
  fe() {
    local file
    file="$(find . -type f 2>/dev/null | fzf)" && "$EDITOR" "$file"
  }
else
  # Sensible non-fzf fallbacks
  fcd() {
    printf '%s\n' "fzf is not installed"
    return 1
  }

  fe() {
    printf '%s\n' "fzf is not installed"
    return 1
  }
fi

# Enable aliases to be sudo'ed
alias sudo='sudo '

# Python: defer to mise (shims set up in common.sh) instead of pinning a version.

# Navigation
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias home="cd ~"
alias -- -="cd -"

# Shortcuts
alias downloads="cd ~/Downloads"
alias desktop="cd ~/Desktop"
# Single-quoted so $CODE_DIR (common.sh) is read when the alias runs.
# (named cdcode, not code — `code` is the VS Code CLI)
alias cdcode='cd "$CODE_DIR"'
alias h="history"

# Common project paths
# (named cdjobs, not jobs — `jobs` would shadow the job-control builtin)
alias cdjobs='cd "$CODE_DIR/jobs"'
alias integrity-ai='cd "$CODE_DIR/is-public-sites/IntegrityLandingPage"'
alias obtool='cd "$CODE_DIR/observability-toolkit"'
alias obtool-ui='cd "$CODE_DIR/observability-toolkit/dashboard"'
alias tcad='cd "$CODE_DIR/is-public-sites/tcad-scraper"'
alias blog='cd "$CODE_DIR/personal-site"'
alias ast='cd "$CODE_DIR/ast-grep-mcp"'

# handy extras
# Single-quoted: reads doppler-secrets.sh's defaults when the alias runs.
alias dp='doppler secrets --project "$DEFAULT_PROJECT" --config "$DEFAULT_CONFIG" --' # get doppler value

ips() {
  ifconfig -a | grep -o 'inet6\? \(addr:\)\?\s\?\(\(\([0-9]\+\.\)\{3\}[0-9]\+\)\|[a-fA-F0-9:]\+\)' | awk '{ sub(/inet6? (addr:)? ?/, ""); print }'
}

alias cleanup="find . -type f -name '*.DS_Store' -ls -delete"
alias map="xargs -n1"
alias week='date +%V'
alias timer='echo "Timer started. Stop with Ctrl-D." && date && time cat && date'
alias reload='exec "$SHELL" -l'
# URL-encode strings (python)
alias urlencode='python3 -c "import sys, urllib.parse; print(urllib.parse.quote_plus(sys.argv[1]))"'

GET()     { lwp-request -m GET     "$@"; }
HEAD()    { lwp-request -m HEAD    "$@"; }
POST()    { lwp-request -m POST    "$@"; }
PUT()     { lwp-request -m PUT     "$@"; }
DELETE()  { lwp-request -m DELETE  "$@"; }
TRACE()   { lwp-request -m TRACE   "$@"; }
OPTIONS() { lwp-request -m OPTIONS "$@"; }

# macOS specific aliases
if [ "$PLATFORM" = macos ]; then   # set by common.sh
    # Volume control
    alias stfu="osascript -e 'set volume output muted true'"
    alias pumpitup="osascript -e 'set volume 7'"
    c() { tr -d '\n' | pbcopy; }

   # Kill Chrome renderer tabs
    chromekill() { ps ux | grep '[C]hrome Helper --type=renderer' | grep -v extension-process | tr -s ' ' | cut -d ' ' -f2 | xargs kill; }

    # Lock screen (CGSession was removed from modern macOS; display sleep
    # locks when "require password after sleep" is enabled)
    alias afk="pmset displaysleepnow"

    # Hash fallbacks
    command -v md5sum > /dev/null || alias md5sum="md5"
    command -v sha1sum > /dev/null || alias sha1sum="shasum"

    # PlistBuddy
    alias plistbuddy="/usr/libexec/PlistBuddy"

    # System update (no gem update: SIP blocks writes to system Ruby)
    alias update='sudo softwareupdate -i -a; brew update; brew upgrade; brew cleanup; npm install -g npm@latest; npm update -g'

    # Applications
    alias chrome="/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome"

    # Network
    alias localip="ipconfig getifaddr en0"
    alias ip=localip   # macOS only: on Linux `ip` is iproute2
    alias flush="dscacheutil -flushcache && killall -HUP mDNSResponder"

    # Network monitoring
    httpdump() { sudo tcpdump -i en1 -n -s 0 -w - | grep -a -o -E 'Host\: .*|GET /.*'; }

    # Trash and system logs
    alias emptytrash="sudo rm -rfv /Volumes/*/.Trashes; sudo rm -rfv ~/.Trash; sudo rm -rfv /private/var/log/asl/*.asl"

    # Finder visibility
    alias show="defaults write com.apple.finder AppleShowAllFiles -bool true && killall Finder"
    alias hidedesktop="defaults write com.apple.finder CreateDesktop -bool false && killall Finder"
    alias showdesktop="defaults write com.apple.finder CreateDesktop -bool true && killall Finder"

    # LaunchServices cleanup
    alias lscleanup="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -kill -r -domain local -domain system -domain user && killall Finder"

    # Spotlight
    alias spoton="sudo mdutil -a -i on"
elif command -v xclip >/dev/null 2>&1; then
    c() { tr -d '\n' | xclip -selection clipboard; }
elif command -v xsel >/dev/null 2>&1; then
    c() { tr -d '\n' | xsel --clipboard; }
fi

# Explicit Wireshark tshark alias (removed from PATH for security).
# Only alias when the macOS bundle exists, so on Linux a real tshark on PATH
# is not shadowed by a nonexistent path.
[[ -x '/Applications/Wireshark.app/Contents/MacOS/tshark' ]] && \
    alias tshark='/Applications/Wireshark.app/Contents/MacOS/tshark'

unset _bat_cmd
