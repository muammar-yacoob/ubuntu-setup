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

# fnm fallback: the fnm binary is missing but its node install is still on disk,
# so add the node bin directly. Remove this if fnm is ever reinstalled.
if not type -q fnm
    set -gx PATH /home/spark/.local/share/fnm/node-versions/v24.20.0/installation/bin $PATH
end
