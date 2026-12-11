# Bash prompt configuration

# Colors — cache `tput` output per-TERM to avoid 7 forks at every shell start.
# Rebuilt by common.sh's _dotfiles_cache when this file changes; fails (falling
# back to plain ANSI codes below) when the terminal has no color support.
_tput_colors() {
    tput setaf 1 &> /dev/null || return 1
    printf 'bold=%q\n'   "$(tput bold)"
    printf 'reset=%q\n'  "$(tput sgr0)"
    # Solarized colors, taken from http://git.io/solarized-colors.
    printf 'blue=%q\n'   "$(tput setaf 33)"
    printf 'green=%q\n'  "$(tput setaf 64)"
    printf 'red=%q\n'    "$(tput setaf 124)"
    printf 'white=%q\n'  "$(tput setaf 15)"
    printf 'yellow=%q\n' "$(tput setaf 136)"
}
_tput_cache="tput-colors.${TERM:-unknown}.sh"

if declare -F _dotfiles_cache > /dev/null &&
   _dotfiles_cache "$_tput_cache" "${BASH_SOURCE[0]}" -- _tput_colors; then
    source "$DOTFILES_CACHE_DIR/$_tput_cache"
else
    bold=''
    reset="\e[0m"
    blue="\e[1;34m"
    green="\e[1;32m"
    red="\e[1;31m"
    white="\e[1;37m"
    yellow="\e[1;33m"
fi
unset -f _tput_colors
unset _tput_cache

# Highlight the user name when logged in as root.
if [[ "${USER}" == "root" ]]; then
    userStyle="${red}";
else
    userStyle="${yellow}";
fi;

# Highlight the hostname when connected via SSH.
if [[ "${SSH_TTY}" ]]; then
    hostStyle="${bold}${red}";
else
    hostStyle="${green}";
fi;

# Set the terminal title and prompt.
PS1="\[\033]0;\W\007\]"; # working directory base name
PS1+="\[${bold}\]\n"; # newline
PS1+="\[${userStyle}\]\u"; # username
PS1+="\[${white}\]@";
PS1+="\[${hostStyle}\]\h"; # host
PS1+="\[${white}\]: ";
PS1+="\[${blue}\]\w"; # working directory full path
if command -v __git_ps1 >/dev/null 2>&1; then
    PS1+="\[${red}\]\$(__git_ps1 ' (%s)')"; # Git repository details
fi
PS1+="\n";
PS1+="\[${white}\]\$ \[${reset}\]"; # `$` (and reset color)

PS2="\[${yellow}\]→ \[${reset}\]";
