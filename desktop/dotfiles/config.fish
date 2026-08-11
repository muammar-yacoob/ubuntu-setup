# ~/.config/fish/config.fish  —  Muammar
set -gx EDITOR nano
set -gx PATH $HOME/.local/bin $HOME/.bun/bin $PATH
set -g fish_greeting                     # no startup banner

# fnm (Node)
type -q fnm; and fnm env --use-on-cd | source

# Bun completions
test -s $HOME/.bun/_bun; and source $HOME/.bun/_bun

# Starship prompt
type -q starship; and starship init fish | source

# zoxide (smart cd — learns your frequent dirs, use `z foo` instead of `cd`)
type -q zoxide; and zoxide init fish | source

# pay-respects (thefuck alternative, rust — instant, no python startup lag)
# type a bad command, then just run `fuck` to get a corrected suggestion
type -q pay-respects; and eval "$(pay-respects fish --alias fuck)"

# ── aliases ──────────────────────────────────────────────
alias ll   'eza -la --icons --git'
alias la   'eza -a --icons'
alias ls   'eza --icons'
alias cat  'bat --paging=never'
alias tree 'eza --tree --icons'
alias gs   'git status'
alias ga   'git add -A'
alias gc   'git commit -m'
alias gp   'git push'
alias gl   'git pull'
alias gco  'git checkout'
alias ..   'cd ..'
alias ...  'cd ../..'
alias proj 'cd ~/projects'
alias update 'sudo apt update && sudo apt upgrade -y && flatpak update -y'

# quick project jumper (fzf)
function p
    cd ~/projects/(ls ~/projects | fzf)
end

# quick tldr alias in case the man-page habit dies hard
alias help 'tldr'
