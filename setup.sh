#!/usr/bin/env bash
# ============================================================
#  Ubuntu dev machine bootstrap  —  Muammar / SparkGames
#  Run on a FRESH Ubuntu (LTS) install:
#     git clone <this repo> ubuntu-setup && cd ubuntu-setup && bash setup.sh
#  or one-liner once hosted on GitHub:
#     curl -fsSL https://raw.githubusercontent.com/muammar-yacoob/ubuntu-setup/main/setup.sh | bash
# ============================================================
set -euo pipefail

### ─── CONFIG (edit these) ─────────────────────────────────
GIT_NAME="Muammar Yacoob"
GIT_EMAIL="muammar.yacoob@gmail.com"
GDRIVE_TOOL="insync"            # "insync" = GUI mirror (like Drive for Desktop) | "rclone" = free CLI
PROJECTS_DIR="$HOME/projects"
### ────────────────────────────────────────────────────────

log(){ printf "\n\033[1;36m▶ %s\033[0m\n" "$1"; }
have(){ command -v "$1" >/dev/null 2>&1; }
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

[ "$(id -u)" -eq 0 ] && { echo "Run as your normal user (not root/sudo)."; exit 1; }
grep -qi ubuntu /etc/os-release || echo "⚠ Not Ubuntu — continuing anyway."
export DEBIAN_FRONTEND=noninteractive

log "apt update + upgrade"
sudo apt-get update -y && sudo apt-get upgrade -y

log "Core dev packages"
sudo apt-get install -y \
  build-essential git curl wget unzip zip ca-certificates gnupg lsb-release \
  software-properties-common apt-transport-https \
  ripgrep fd-find fzf bat eza jq htop btop tree ncdu neofetch \
  python3 python3-pip python3-venv fonts-firacode
# ubuntu renames these binaries — add friendly symlinks
have batcat && ! have bat && sudo ln -sf "$(command -v batcat)" /usr/local/bin/bat || true
have fdfind && ! have fd && sudo ln -sf "$(command -v fdfind)" /usr/local/bin/fd || true

log "Extra CLI tools (from your WSL)"
sudo apt-get install -y ffmpeg imagemagick adb cmake openjdk-17-jdk screen zsh sl neofetch

log "Flatpak + Flathub"
sudo apt-get install -y flatpak gnome-software-plugin-flatpak || sudo apt-get install -y flatpak
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true

log "Fish shell (set as default)"
sudo apt-add-repository -y ppa:fish-shell/release-3 || true
sudo apt-get update -y && sudo apt-get install -y fish
FISH_PATH="$(command -v fish)"
grep -qx "$FISH_PATH" /etc/shells || echo "$FISH_PATH" | sudo tee -a /etc/shells >/dev/null
[ "${SHELL:-}" = "$FISH_PATH" ] || chsh -s "$FISH_PATH" || echo "chsh later: chsh -s $FISH_PATH"

log "Starship prompt"
have starship || curl -sS https://starship.rs/install.sh | sh -s -- -y

log "Fisher + fish plugins"
fish -c 'curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher install jorgebucaran/fisher jorgebucaran/nvm.fish patrickf1/fzf.fish jorgebucaran/autopair.fish jethrokuan/z' || true

log "fnm (Node LTS) + Bun"
have fnm || curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
export PATH="$HOME/.local/share/fnm:$PATH"; eval "$(fnm env 2>/dev/null || true)"
have fnm && fnm install --lts || true
have bun || curl -fsSL https://bun.sh/install | bash

log "GitHub CLI"
have gh || { curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg status=none; sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg; echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null; sudo apt-get update -y; sudo apt-get install -y gh; }

log "Docker Engine"
have docker || { curl -fsSL https://get.docker.com | sh; sudo usermod -aG docker "$USER"; }

log "VS Code"
have code || { curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | sudo dd of=/usr/share/keyrings/microsoft.gpg status=none; echo "deb [arch=amd64 signed-by=/usr/share/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/code stable main" | sudo tee /etc/apt/sources.list.d/vscode.list >/dev/null; sudo apt-get update -y; sudo apt-get install -y code; }

log "Bitwarden (secrets vault)"
flatpak install -y flathub com.bitwarden.desktop || true

log "OnlyOffice Desktop Editors"
flatpak install -y flathub org.onlyoffice.desktopeditors || true

log "Claude Desktop (official Linux beta)"
have claude-desktop || {
  sudo curl -fsSLo /usr/share/keyrings/claude-desktop-archive-keyring.asc https://downloads.claude.ai/claude-desktop/key.asc
  echo "deb [arch=amd64,arm64 signed-by=/usr/share/keyrings/claude-desktop-archive-keyring.asc] https://downloads.claude.ai/claude-desktop/apt/stable stable main" | sudo tee /etc/apt/sources.list.d/claude-desktop.list >/dev/null
  sudo apt-get update -y && sudo apt-get install -y claude-desktop || echo "⚠ Claude Desktop failed — see code.claude.com/docs/en/desktop-linux"
}

log "Global npm CLI tools (from your WSL)"
npm install -g \
  @anthropic-ai/claude-code @google/gemini-cli @playwright/mcp chrome-devtools-mcp \
  @upstash/qstash-cli neonctl ngrok pm2 stripe vercel task-master-ai || true

log ".NET SDK"
have dotnet || sudo snap install dotnet-sdk --classic || true

log "Google Chrome"
have google-chrome || {
  curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | sudo gpg --dearmor -o /usr/share/keyrings/google-chrome.gpg
  echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" | sudo tee /etc/apt/sources.list.d/google-chrome.list >/dev/null
  sudo apt-get update -y && sudo apt-get install -y google-chrome-stable || true
}

log "Git config + SSH key"
git config --global user.name "$GIT_NAME"
git config --global user.email "$GIT_EMAIL"
git config --global init.defaultBranch main
git config --global pull.rebase false
[ -f "$HOME/.ssh/id_ed25519" ] || ssh-keygen -t ed25519 -C "$GIT_EMAIL" -f "$HOME/.ssh/id_ed25519" -N ""

# ── Google Drive ────────────────────────────────────────────
if [ "$GDRIVE_TOOL" = "insync" ]; then
  log "Insync (Google Drive GUI mirror)"
  have insync || {
    curl -fsSL https://d2t3ff60b2tol4.cloudfront.net/repomd.xml.key | gpg --dearmor | sudo dd of=/usr/share/keyrings/insync.gpg status=none || true
    echo "deb [signed-by=/usr/share/keyrings/insync.gpg] http://apt.insync.io/ubuntu $(lsb_release -cs) non-free contrib" | sudo tee /etc/apt/sources.list.d/insync.list >/dev/null
    sudo apt-get update -y && sudo apt-get install -y insync || echo "⚠ Insync repo failed — grab the .deb from https://www.insynchq.com/downloads"
  }
else
  log "rclone (Google Drive CLI — free)"
  have rclone || curl -fsSL https://rclone.org/install.sh | sudo bash
  echo "Next: 'rclone config' -> new remote named 'gdrive' -> then bisync your folders."
fi

# ── dotfiles: fish config + starship ────────────────────────
log "Installing fish + starship configs"
mkdir -p "$HOME/.config/fish"
[ -f "$SCRIPT_DIR/config.fish" ] && cp "$SCRIPT_DIR/config.fish" "$HOME/.config/fish/config.fish"
[ -f "$SCRIPT_DIR/starship.toml" ] && cp "$SCRIPT_DIR/starship.toml" "$HOME/.config/starship.toml"

# ── clone projects ──────────────────────────────────────────
log "Cloning projects into $PROJECTS_DIR"
mkdir -p "$PROJECTS_DIR"
if [ -f "$SCRIPT_DIR/repos.txt" ]; then
  while IFS= read -r r; do
    r="${r%%#*}"; r="$(echo "$r" | xargs)"; [ -z "$r" ] && continue
    name="$(basename "$r" .git)"
    [ -d "$PROJECTS_DIR/$name" ] && { echo "  skip $name (exists)"; continue; }
    echo "  cloning $name"; git -C "$PROJECTS_DIR" clone "$r" || echo "  ⚠ failed $name (run 'gh auth login' first for SSH access)"
  done < "$SCRIPT_DIR/repos.txt"
fi

log "✅ DONE — reboot, then:"
cat <<'NEXT'
  1. gh auth login              (uploads your SSH key to GitHub)
  2. Open Insync -> sign in -> re-mirror your Drive folders (Dox, SparkGames) back to ~/
  3. Open Bitwarden -> sign in -> restore passwords
  4. Log out/in once so fish + docker group take effect
NEXT
