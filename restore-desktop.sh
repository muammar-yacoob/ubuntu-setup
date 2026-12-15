#!/usr/bin/env bash
# ============================================================
#  Apply the captured desktop state on a fresh machine.
#  Run AFTER setup.sh (it assumes fish, flatpak and node already exist):
#     cd ~/ubuntu-setup && bash restore-desktop.sh
#  The mirror image of this script is capture.sh.
# ============================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
log(){ printf "\n\033[1;36m▶ %s\033[0m\n" "$1"; }
have(){ command -v "$1" >/dev/null 2>&1; }

[ "$(id -u)" -eq 0 ] && { echo "Run as your normal user (not root/sudo)."; exit 1; }

# Dotfiles are setup.sh's job — it installs config.fish and the prompt config.
# desktop/dotfiles/ here is a snapshot for diffing drift, not something to apply.

# ── hand-written scripts ────────────────────────────────────
log "Scripts → ~/bin and ~/.local/bin"
mkdir -p "$HOME/bin" "$HOME/.local/bin" "$HOME/scripts"
for f in "$REPO"/bin/*; do
  [ -f "$f" ] || continue
  case "$(basename "$f")" in
    screenshot.js) dest="$HOME/scripts" ;;
    *)             dest="$HOME/bin"     ;;
  esac
  install -Dm755 "$f" "$dest/$(basename "$f")"
done
for f in "$REPO"/local-bin/*; do
  [ -f "$f" ] || continue
  install -Dm755 "$f" "$HOME/.local/bin/$(basename "$f")"
done
# screenshot.js drives Playwright; ~/scripts needs its own install.
if [ -f "$HOME/scripts/screenshot.js" ] && [ ! -d "$HOME/scripts/node_modules" ]; then
  echo "  note: run 'cd ~/scripts && npm i playwright && npx playwright install chromium'"
fi

# ── GNOME extensions ────────────────────────────────────────
log "GNOME shell extensions"
EXT_DIR="$HOME/.local/share/gnome-shell/extensions"
mkdir -p "$EXT_DIR"
for ext in "$REPO"/gnome-extensions/*; do
  [ -d "$ext" ] || continue
  name="$(basename "$ext")"
  rm -rf "${EXT_DIR:?}/$name"
  cp -r "$ext" "$EXT_DIR/$name"
  # Schemas ship as XML only; compile them or the extension fails to enable.
  if [ -d "$EXT_DIR/$name/schemas" ]; then
    glib-compile-schemas "$EXT_DIR/$name/schemas" 2>/dev/null || echo "  !! schema compile failed for $name"
  fi
  echo "  installed $name"
done

# ── Qt/KDE app theming ──────────────────────────────────────
# Kirigami apps (kdeconnect-sms) ignore the GTK palette and render light even
# on a dark GNOME. kdeglobals carries the BreezeDark colours; qt-theme.conf
# points QtQuick Controls at the style that actually reads them.
# Takes effect at next login (environment.d is read by the systemd user manager).
log "Qt theme (dark Kirigami/KDE apps)"
mkdir -p "$HOME/.config/environment.d"
cp -f "$REPO/desktop/qt/kdeglobals"     "$HOME/.config/kdeglobals"                     2>/dev/null || true
cp -f "$REPO/desktop/qt/qt-theme.conf"  "$HOME/.config/environment.d/qt-theme.conf"    2>/dev/null || true

# ── Claude Code config (non-secret) ─────────────────────────
# MCP tokens / OAuth live in restore-secrets.sh's bundle, not here.
log "Claude Code config (settings + plugin marketplaces)"
mkdir -p "$HOME/.claude/plugins"
cp -f "$REPO/desktop/dotfiles/claude/settings.json"       "$HOME/.claude/settings.json"       2>/dev/null || true
cp -f "$REPO/desktop/dotfiles/claude/settings.local.json" "$HOME/.claude/settings.local.json" 2>/dev/null || true
cp -f "$REPO/desktop/dotfiles/claude/known_marketplaces.json" "$HOME/.claude/plugins/known_marketplaces.json" 2>/dev/null || true

# ── autostart + user timers ─────────────────────────────────
log "Autostart entries + systemd user units"
mkdir -p "$HOME/.config/autostart" "$HOME/.config/systemd/user"
cp -f "$REPO"/desktop/autostart/*.desktop "$HOME/.config/autostart/" 2>/dev/null || true
cp -f "$REPO"/desktop/systemd/*.service "$REPO"/desktop/systemd/*.timer "$HOME/.config/systemd/user/" 2>/dev/null || true
systemctl --user daemon-reload 2>/dev/null || true
for t in "$REPO"/desktop/systemd/*.timer; do
  [ -f "$t" ] && systemctl --user enable --now "$(basename "$t")" 2>/dev/null || true
done

# ── flatpaks (the capture tools live here) ──────────────────
if have flatpak && [ -f "$REPO/packages/flatpaks.txt" ]; then
  log "Flatpaks"
  flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
  while read -r app; do
    [ -z "$app" ] && continue
    flatpak install -y flathub "$app" || echo "  !! $app failed"
  done < "$REPO/packages/flatpaks.txt"
fi

# ── snaps (apps only — base/infra snaps come with Ubuntu) ───
if have snap && [ -f "$REPO/packages/snaps.txt" ]; then
  log "Snaps"
  SNAP_SKIP='^(bare|core[0-9]*|snapd.*|gnome-[0-9].*|gtk-common-themes|mesa-.*|ffmpeg-.*|firmware-updater|desktop-security-center|prompting-client|snap-store|firefox|Name)$'
  while read -r app _; do
    [ -z "$app" ] && continue
    echo "$app" | grep -qE "$SNAP_SKIP" && continue
    snap list "$app" >/dev/null 2>&1 && continue
    sudo snap install "$app" 2>/dev/null || sudo snap install --classic "$app" || echo "  !! $app failed"
  done < "$REPO/packages/snaps.txt"
fi

# ── dconf LAST ──────────────────────────────────────────────
# After the extensions exist, so enabled-extensions points at something real.
log "dconf (GNOME settings, keybindings, screenshot bindings)"
dconf load / < "$REPO/desktop/dconf.ini"

log "✅ Desktop restored. Log out and back in for the shell extensions and"
cat <<'NEXT'
   autostart entries to take effect. Then check:
     - Super+S       → QuickCap menu (screenshot / OCR / GIF)
     - Print         → GNOME region screenshot UI
     - Super+V       → CopyQ clipboard history
     - Ctrl+Shift+Alt+R → screen recorder
   packages/apt-manual.txt and packages/snaps.txt are inventories for
   reference, not installed by this script — setup.sh covers the ones
   that matter.
NEXT
