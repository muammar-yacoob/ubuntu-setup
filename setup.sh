#!/usr/bin/env bash
# ============================================================
#  Ubuntu dev machine bootstrap  —  Muammar / SparkGames
#  Run on a FRESH Ubuntu (LTS) install:
#     wget -qO- https://raw.githubusercontent.com/muammar-yacoob/ubuntu-setup/main/setup.sh | bash
#  or if wget is missing too:
#     sudo apt install -y wget && wget -qO- https://raw.githubusercontent.com/muammar-yacoob/ubuntu-setup/main/setup.sh | bash
# ============================================================
set -euo pipefail

# ── Bootstrap: ensure git+curl exist before anything else ──
for dep in git curl wget; do
  command -v "$dep" >/dev/null 2>&1 || { echo "Installing $dep..."; sudo apt-get update -qq && sudo apt-get install -y -qq "$dep"; }
done
# If running via curl/wget pipe, clone the full repo for config files
if [ ! -f "setup.sh" ]; then
  git clone https://github.com/muammar-yacoob/ubuntu-setup.git /tmp/ubuntu-setup 2>/dev/null || true
  [ -d /tmp/ubuntu-setup ] && cd /tmp/ubuntu-setup && exec bash setup.sh
fi

### ─── CONFIG (edit these) ─────────────────────────────────
GIT_NAME="Muammar Yacoob"
GIT_EMAIL="muammar.yacoob@gmail.com"
GDRIVE_TOOL="rclone"            # "rclone" = free CLI (default) | "insync" = paid GUI mirror
PROJECTS_DIR="$HOME/projects"
REPOS_MODE="auto-recent"        # auto-recent | auto-all | file   (see repos.txt)
REPOS_DAYS=120                  # for auto-recent: how far back counts as "active"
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
  ripgrep fd-find fzf bat jq htop btop tree ncdu \
  python3 python3-pip python3-venv fonts-firacode
# Not in every release's repos (eza/ptyxis/fastfetch entered at 24.10+) —
# install one by one so a missing package can't kill the whole script.
for p in eza ptyxis fastfetch; do
  sudo apt-get install -y "$p" || echo "⚠ $p not in this release's repos — skipped"
done
# ubuntu renames these binaries — add friendly symlinks
have batcat && ! have bat && sudo ln -sf "$(command -v batcat)" /usr/local/bin/bat || true
have fdfind && ! have fd && sudo ln -sf "$(command -v fdfind)" /usr/local/bin/fd || true

log "Extra CLI tools (from your WSL)"
sudo apt-get install -y ffmpeg imagemagick adb cmake openjdk-17-jdk screen zsh sl

log "Radeon 780M video accel (hw encode/decode for ffmpeg) + Nerd Font"
sudo apt-get install -y mesa-va-drivers mesa-vdpau-drivers vainfo || true
# Nerd Font so the starship prompt renders glyphs instead of tofu boxes
sudo apt-get install -y fonts-hack-nerd-font 2>/dev/null || {
  mkdir -p "$HOME/.local/share/fonts"
  curl -fsSL -o /tmp/Hack.zip https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Hack.zip \
    && unzip -oq /tmp/Hack.zip -d "$HOME/.local/share/fonts" && fc-cache -f >/dev/null 2>&1 || true
}

log "Flatpak + Flathub"
sudo apt-get install -y flatpak gnome-software-plugin-flatpak || sudo apt-get install -y flatpak
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true

log "Fish shell (set as default)"
# 24.04+ ships a current fish in universe. The release-3 PPA has no build for
# newer LTS codenames and would hard-fail this script under `set -e`.
sudo apt-get install -y fish || {
  sudo apt-add-repository -y ppa:fish-shell/release-3 || true
  sudo apt-get update -y && sudo apt-get install -y fish
}
FISH_PATH="$(command -v fish)"
grep -qx "$FISH_PATH" /etc/shells || echo "$FISH_PATH" | sudo tee -a /etc/shells >/dev/null
[ "${SHELL:-}" = "$FISH_PATH" ] || chsh -s "$FISH_PATH" || echo "chsh later: chsh -s $FISH_PATH"

mkdir -p "$HOME/.local/bin" "$HOME/bin"
log "oh-my-posh prompt (+ starship as a fallback)"
have oh-my-posh || curl -s https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin" || echo "⚠ oh-my-posh install failed — re-run later"
have starship   || curl -sS https://starship.rs/install.sh | sh -s -- -y || echo "⚠ starship install failed — re-run later"

log "zoxide (smarter cd) + pay-respects (command correction, type 'f')"
have zoxide || sudo apt-get install -y zoxide || curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh
# pay-respects is the maintained Rust replacement for thefuck; thefuck is
# Python and breaks on modern Python (it still imports the removed `imp` module)
have pay-respects || curl -sSf https://raw.githubusercontent.com/iffse/pay-respects/main/install.sh | sh 2>/dev/null || true

log "Fisher + fish plugins"
fish -c 'curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher install jorgebucaran/fisher jorgebucaran/nvm.fish patrickf1/fzf.fish jorgebucaran/autopair.fish jethrokuan/z' || true

log "fnm (Node LTS) + Bun"
have fnm || curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell || echo "⚠ fnm install failed — re-run later"
export PATH="$HOME/.local/share/fnm:$PATH"
if have fnm; then
  fnm install --lts || true
  fnm use --install-if-missing lts-latest || true
  # re-eval AFTER the install so node/npm are on PATH for the npm -g step below
  eval "$(fnm env 2>/dev/null || true)"
  NODE_BIN="$(dirname "$(fnm exec --using=lts-latest command -v node 2>/dev/null || true)" 2>/dev/null || true)"
  [ -n "$NODE_BIN" ] && [ -d "$NODE_BIN" ] && export PATH="$NODE_BIN:$PATH"
fi
have bun || curl -fsSL https://bun.sh/install | bash || echo "⚠ bun install failed — re-run later"
export PATH="$HOME/.bun/bin:$PATH"

log "GitHub CLI"
have gh || { curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg status=none; sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg; echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null; sudo apt-get update -y; sudo apt-get install -y gh; }

log "Docker Engine"
have docker || { curl -fsSL https://get.docker.com | sh && sudo usermod -aG docker "$USER"; } || echo "⚠ docker install failed — re-run later"

log "VS Code"
have code || { curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | sudo dd of=/usr/share/keyrings/microsoft.gpg status=none; echo "deb [arch=amd64 signed-by=/usr/share/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/code stable main" | sudo tee /etc/apt/sources.list.d/vscode.list >/dev/null; sudo apt-get update -y; sudo apt-get install -y code; }

# `|| true` on a flatpak install hides a total failure: the heading prints, the
# install dies, and the run still ends with a clean-looking DONE. Say so instead.
flat_install(){
  log "$2"
  flatpak install -y flathub "$1" \
    || echo "!! $2 did NOT install. Retry after reboot:  flatpak install -y flathub $1"
}
flat_install com.bitwarden.desktop         "Bitwarden (secrets vault)"
flat_install org.onlyoffice.desktopeditors "OnlyOffice Desktop Editors"

log "Claude Desktop (official Linux beta)"
have claude-desktop || {
  sudo curl -fsSLo /usr/share/keyrings/claude-desktop-archive-keyring.asc https://downloads.claude.ai/claude-desktop/key.asc
  echo "deb [arch=amd64,arm64 signed-by=/usr/share/keyrings/claude-desktop-archive-keyring.asc] https://downloads.claude.ai/claude-desktop/apt/stable stable main" | sudo tee /etc/apt/sources.list.d/claude-desktop.list >/dev/null
  sudo apt-get update -y && sudo apt-get install -y claude-desktop || echo "⚠ Claude Desktop failed — see code.claude.com/docs/en/desktop-linux"
}

log "Global npm CLI tools (from your WSL)"
have npm || echo "!! npm NOT on PATH - Claude Code + CLIs will be MISSING. Fix: 'fnm install --lts; fnm use lts-latest' then re-run this script."
have npm && npm install -g \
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

log "OBS Studio (obsproject PPA)"
have obs || {
  sudo add-apt-repository -y ppa:obsproject/obs-studio
  sudo apt-get install -y obs-studio || echo "⚠ obs-studio failed — install later from the PPA"
}

log "Secret-blocking pre-commit hook (global)"
mkdir -p "$HOME/.githooks"
[ -f "$SCRIPT_DIR/githooks/pre-commit" ] && {
  cp "$SCRIPT_DIR/githooks/pre-commit" "$HOME/.githooks/pre-commit"
  chmod +x "$HOME/.githooks/pre-commit"
  git config --global core.hooksPath "$HOME/.githooks"
  echo "  installed: refuses commits containing .env files, private keys or live API keys"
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
    INSYNC_SUITE="$(lsb_release -cs)"
    echo "deb [signed-by=/usr/share/keyrings/insync.gpg] http://apt.insync.io/ubuntu $INSYNC_SUITE non-free contrib" | sudo tee /etc/apt/sources.list.d/insync.list >/dev/null
    sudo apt-get update -y || true
    sudo apt-get install -y insync || {
      echo "!! No Insync build for '$INSYNC_SUITE' - retrying against 'noble' (24.04)"
      echo "deb [signed-by=/usr/share/keyrings/insync.gpg] http://apt.insync.io/ubuntu noble non-free contrib" | sudo tee /etc/apt/sources.list.d/insync.list >/dev/null
      sudo apt-get update -y || true
      sudo apt-get install -y insync || echo "!! Insync failed - grab the .deb from https://www.insynchq.com/downloads, or set GDRIVE_TOOL=rclone"
    }
  }
else
  log "rclone (Google Drive CLI — free)"
  have rclone || curl -fsSL https://rclone.org/install.sh | sudo bash
fi

# ── rclone config (interactive if no gdrive remote exists) ────
if ! rclone listremotes 2>/dev/null | grep -q "gdrive:"; then
  log "Configure rclone for Google Drive"
  echo "  Creating 'gdrive' remote - follow the browser auth flow."
  rclone config create gdrive drive scope=drive || {
    echo "  !! rclone config failed. Run 'rclone config' manually, then re-run this script."
  }
fi

# ── Restore Claude config from Drive backup ───────────────────
BACKUP_REMOTE="gdrive:PC Migration Backup/ThinkPad-Migration-2026-12-15"
if rclone listremotes 2>/dev/null | grep -q "gdrive:"; then

  # SSH keys, .gitconfig, gh + rclone auth, fish config, .npmrc — the old
  # machine's copies are authoritative and make every later auth step a no-op.
  if [ ! -f "$HOME/.config/.critical-configs-restored" ]; then
    log "Restoring critical configs (SSH keys, gh/rclone auth, gitconfig)"
    rclone copy "$BACKUP_REMOTE/critical-configs-20261215.tar.gz" /tmp/ 2>/dev/null && \
      tar xzf /tmp/critical-configs-20261215.tar.gz -C "$HOME" && \
      rm -f /tmp/critical-configs-20261215.tar.gz && {
        chmod 700 "$HOME/.ssh"; chmod 600 "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa" 2>/dev/null || true
        git config --global core.hooksPath "$HOME/.githooks"
        mkdir -p "$HOME/.config"; touch "$HOME/.config/.critical-configs-restored"
        echo "  restored"
      } || echo "  !! failed"
  else
    echo "  skip critical configs (already restored)"
  fi

  if [ ! -d "$HOME/.claude/agents" ]; then
    log "Restoring Claude config (agents, skills, hooks, settings)"
    rclone copy "$BACKUP_REMOTE/claude-config-20261215.tar.gz" /tmp/ 2>/dev/null && \
      tar xzf /tmp/claude-config-20261215.tar.gz -C "$HOME" && \
      rm -f /tmp/claude-config-20261215.tar.gz && echo "  restored" || echo "  !! failed"
  else
    echo "  skip Claude config (already exists)"
  fi

  if [ ! -d "$HOME/.claude/projects/-home-spark/memory" ]; then
    log "Restoring Claude memory (818 files across 23 projects)"
    rclone copy "$BACKUP_REMOTE/claude-memory-20261215.tar.gz" /tmp/ 2>/dev/null && \
      tar xzf /tmp/claude-memory-20261215.tar.gz -C "$HOME" && \
      rm -f /tmp/claude-memory-20261215.tar.gz && echo "  restored" || echo "  !! failed"
  else
    echo "  skip Claude memory (already exists)"
  fi

  if [ ! -d "$HOME/Dox" ]; then
    log "Restoring ~/Dox from Drive (403MB)"
    rclone copy "$BACKUP_REMOTE/dox-20261215.tar.gz" /tmp/ -P 2>/dev/null && \
      tar xzf /tmp/dox-20261215.tar.gz -C "$HOME" && \
      rm -f /tmp/dox-20261215.tar.gz && echo "  restored" || echo "  !! failed"
  else
    echo "  skip ~/Dox (already exists)"
  fi

  if [ ! -d "$HOME/SparkGames" ]; then
    log "Restoring ~/SparkGames from Drive (596MB)"
    rclone copy "$BACKUP_REMOTE/sparkgames-20261215.tar.gz" /tmp/ -P 2>/dev/null && \
      tar xzf /tmp/sparkgames-20261215.tar.gz -C "$HOME" && \
      rm -f /tmp/sparkgames-20261215.tar.gz && echo "  restored" || echo "  !! failed"
  else
    echo "  skip ~/SparkGames (already exists)"
  fi

fi

# ── dotfiles: fish config + starship ────────────────────────
log "Installing fish + prompt configs"
mkdir -p "$HOME/.config/fish" "$HOME/.config/oh-my-posh"
[ -f "$SCRIPT_DIR/config.fish" ]     && cp "$SCRIPT_DIR/config.fish"     "$HOME/.config/fish/config.fish"
[ -f "$SCRIPT_DIR/theme.omp.json" ]  && cp "$SCRIPT_DIR/theme.omp.json"  "$HOME/.config/oh-my-posh/theme.omp.json"
[ -f "$SCRIPT_DIR/starship.toml" ]   && cp "$SCRIPT_DIR/starship.toml"   "$HOME/.config/starship.toml"
# API keys live here, never in config.fish (which is committed)
if [ ! -f "$HOME/.config/fish/secrets.fish" ]; then
  printf '# API keys only. chmod 600. Never commit.\n# set -gx GROQ_API_KEY gsk_...\n' > "$HOME/.config/fish/secrets.fish"
  chmod 600 "$HOME/.config/fish/secrets.fish"
  echo "  created ~/.config/fish/secrets.fish for your API keys"
fi

# ── clone projects ──────────────────────────────────────────
log "GitHub auth (needed before any clone can succeed)"
if have gh && ! gh auth status >/dev/null 2>&1; then
  echo "  Not logged in. Opening 'gh auth login' - pick GitHub.com, HTTPS, login via browser."
  gh auth login || echo "  !! gh auth login skipped - clones below will fail; re-run this script after logging in."
fi
have gh && gh auth setup-git >/dev/null 2>&1 || true
# Upload the SSH key we generated so future git+ssh also works
if have gh && [ -f "$HOME/.ssh/id_ed25519.pub" ]; then
  gh ssh-key add "$HOME/.ssh/id_ed25519.pub" --title "$(hostname)" >/dev/null 2>&1 || true
fi

log "Working out which repos to clone (REPOS_MODE=$REPOS_MODE)"
REPO_LIST="$(mktemp)"; trap 'rm -f "$REPO_LIST"' EXIT
case "$REPOS_MODE" in
  auto-all)
    gh repo list --limit 300 --no-archived --json sshUrl -q '.[].sshUrl' > "$REPO_LIST" 2>/dev/null || true
    ;;
  auto-recent)
    CUTOFF=$(date -u -d "-${REPOS_DAYS} days" +%Y-%m-%d 2>/dev/null || echo "1970-01-01")
    gh repo list --limit 300 --no-archived --json sshUrl,pushedAt \
      -q ".[] | select(.pushedAt >= \"$CUTOFF\") | .sshUrl" > "$REPO_LIST" 2>/dev/null || true
    ;;
  *)
    [ -f "$SCRIPT_DIR/repos.txt" ] && cp "$SCRIPT_DIR/repos.txt" "$REPO_LIST"
    ;;
esac
# any explicit entries in repos.txt always win, appended on top of discovery
if [ -f "$SCRIPT_DIR/repos.txt" ] && [ "$REPOS_MODE" != "file" ]; then
  grep -E '^[[:space:]]*[^#[:space:]]' "$SCRIPT_DIR/repos.txt" >> "$REPO_LIST" 2>/dev/null || true
fi
found=$(grep -cE '^[[:space:]]*[^#[:space:]]' "$REPO_LIST" 2>/dev/null || echo 0)
echo "  $found repo(s) to clone"
if [ "$found" = "0" ]; then
  echo "  !! none found. Either 'gh auth login' did not complete, or set REPOS_MODE=\"file\""
  echo "     and list repos in repos.txt, then re-run this script."
fi

log "Cloning projects into $PROJECTS_DIR"
mkdir -p "$PROJECTS_DIR"
CLONE_FAILED=()
if [ -s "$REPO_LIST" ]; then
  while IFS= read -r line; do
    line="${line%%#*}"
    # optional 2nd column renames the local folder
    read -r url dir _ <<<"$line"
    [ -z "${url:-}" ] && continue
    name="${dir:-$(basename "$url" .git)}"
    [ -d "$PROJECTS_DIR/$name" ] && { echo "  skip $name (exists)"; continue; }
    echo "  cloning $name"
    git -C "$PROJECTS_DIR" clone "$url" "$name" >/dev/null 2>&1 || {
      echo "  !! failed $name"
      CLONE_FAILED+=("$name")
    }
  done < "$REPO_LIST"
fi
if [ ${#CLONE_FAILED[@]} -gt 0 ]; then
  echo ""
  echo "  !! ${#CLONE_FAILED[@]} repo(s) did NOT clone: ${CLONE_FAILED[*]}"
  echo "     Fix with 'gh auth login', then re-run this script (it is idempotent)."
fi

# ── restore project .env files (never committed, backed up to Drive) ──
if rclone listremotes 2>/dev/null | grep -q "gdrive:" && [ ! -f "$PROJECTS_DIR/.env" ]; then
  log "Restoring project .env files from Drive"
  rclone copy "$BACKUP_REMOTE/project-env-files-20261215.tar.gz" /tmp/ 2>/dev/null && \
    tar xzf /tmp/project-env-files-20261215.tar.gz -C "$HOME" --skip-old-files && \
    rm -f /tmp/project-env-files-20261215.tar.gz && echo "  restored" || echo "  !! failed"
fi

# ── desktop: dconf settings, GNOME extensions, autostarts, ~/bin ──
log "Restoring desktop settings (dconf, extensions, keybindings)"
[ -f "$SCRIPT_DIR/restore-desktop.sh" ] && bash "$SCRIPT_DIR/restore-desktop.sh" || true

log "✅ DONE — verify with:  bash doctor.sh"
echo
log "Then reboot and:"
cat <<'NEXT'
  1. bash doctor.sh    <- run this FIRST; it reports what ACTUALLY installed
  2. bash restore-secrets.sh ~/secrets-backup-YYYYMMDD.tar.gz.gpg
     Type the FULL filename. A wildcard expands alphabetically to the OLDEST
     backup, so you would restore stale secrets with no error at all.
  3. Open Bitwarden -> sign in -> restore passwords
  4. Log out/in once so fish + docker group take effect
  5. Set your terminal font to "Hack Nerd Font" so prompt glyphs render
  6. Put your API keys in ~/.config/fish/secrets.fish (NOT config.fish)
  7. Run: claude    <- sign in and you're back in business
NEXT
