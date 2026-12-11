# Zsh prompt configuration

# Enable parameter expansion, command substitution and arithmetic expansion in prompts
setopt PROMPT_SUBST

# Colors
autoload -U colors && colors

# Define color variables for easier use.
# typeset -g (not local): this file is sourced at top level, and PROMPT_SUBST
# re-expands these at each prompt — they must outlive the sourcing scope.
typeset -g user_color="%{$fg[yellow]%}"
typeset -g host_color="%{$fg[green]%}"
typeset -g dir_color="%{$fg[blue]%}"
typeset -g git_color="%{$fg[red]%}"
# Own name, NOT reset_color: that would clobber the colors module's variable
# and re-wrap itself every time this file is re-sourced.
typeset -g prompt_reset_color="%{$reset_color%}"

# Highlight the user name when logged in as root
if [[ "${USER}" == "root" ]]; then
    user_color="%{$fg_bold[red]%}"
fi

# Highlight the hostname when connected via SSH
if [[ -n "${SSH_TTY}" ]]; then
    host_color="%{$fg_bold[red]%}"
fi

# Git prompt function, chosen once here rather than on every prompt.
# Fallback: git_current_branch (functions.sh) prints nothing outside a repo.
if (( $+functions[__git_ps1] )); then
    git_prompt_info() { __git_ps1 " (%s)"; }
else
    git_prompt_info() {
        local branch=$(git_current_branch)
        [[ -n "$branch" ]] && echo " ($branch)"
    }
fi

# Build the prompt
PROMPT='${user_color}%n${prompt_reset_color}@${host_color}%m${prompt_reset_color}:${dir_color}%~${prompt_reset_color}${git_color}$(git_prompt_info)${prompt_reset_color}$ '
