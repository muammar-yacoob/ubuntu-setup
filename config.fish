# ~/.config/fish/config.fish  —  Muammar
set -gx EDITOR nano
set -g fish_greeting                     # no startup banner

# ── PATH ──────────────────────────────────────────────────
fish_add_path $HOME/.local/bin
fish_add_path $HOME/.bun/bin
set -gx BUN_INSTALL "$HOME/.bun"

# ── Prompt: oh-my-posh (starship only if oh-my-posh is absent) ──
if type -q oh-my-posh
    oh-my-posh init fish --config ~/.config/oh-my-posh/theme.omp.json | source
else if type -q starship
    starship init fish | source
end

# ── Node / Bun ────────────────────────────────────────────
type -q fnm; and fnm env --use-on-cd | source
test -s $HOME/.bun/_bun; and source $HOME/.bun/_bun

# ── Smarter cd + command correction ───────────────────────
type -q zoxide; and zoxide init fish | source          # z <partial-dir>
type -q pay-respects; and pay-respects fish --alias f | source   # type `f` to fix the last command

# ── Java / Android ────────────────────────────────────────
test -d /usr/lib/jvm/java-17-openjdk-amd64; and set -gx JAVA_HOME /usr/lib/jvm/java-17-openjdk-amd64
test -d $HOME/Android/Sdk; and set -gx ANDROID_HOME $HOME/Android/Sdk; and fish_add_path $ANDROID_HOME/platform-tools

# ── Google Cloud SDK ──────────────────────────────────────
test -f "$HOME/google-cloud-sdk/path.fish.inc"; and source "$HOME/google-cloud-sdk/path.fish.inc"

# ── aliases ───────────────────────────────────────────────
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

# kill whatever is holding a port
function killports
    fuser -k $argv[1]/tcp 2>/dev/null
    and echo "Killed port $argv[1]"
    or echo "Port $argv[1] already free"
end

# drop back to a plain prompt (useful when recording video)
function prompt_simple
    functions -e fish_prompt
    function fish_prompt
        echo -n '> '
    end
end

# ── secrets ───────────────────────────────────────────────
# NEVER put API keys in this file — it is committed to git.
# Put them in ~/.config/fish/secrets.fish (gitignored, chmod 600):
#     set -gx GROQ_API_KEY gsk_...
test -f $HOME/.config/fish/secrets.fish; and source $HOME/.config/fish/secrets.fish
