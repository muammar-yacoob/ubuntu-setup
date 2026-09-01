#!/usr/bin/env bash
# ============================================================
#  Capture THIS machine's desktop state into the repo.
#  Run it whenever you change a setting you want to keep:
#     cd ~/ubuntu-setup && bash capture.sh && git commit -am "sync settings"
#  The mirror image of this script is restore-desktop.sh.
# ============================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
log(){ printf "\n\033[1;36m▶ %s\033[0m\n" "$1"; }

mkdir -p "$REPO"/{desktop/autostart,desktop/systemd,desktop/dotfiles,desktop/qt,desktop/dotfiles/claude,gnome-extensions,bin,packages}

# ── GNOME / dconf ───────────────────────────────────────────
# Everything except per-machine noise and anything with a secret or personal
# payload in it: gsconnect device certs, Evolution's cached calendar bodies,
# per-app notification grants, last-used folders in file-chooser portals.
DCONF_EXCLUDE='^(org/gnome/evolution-data-server|org/gnome/shell/extensions/gsconnect/device|org/gnome/desktop/notifications/application|org/gnome/portal/filechooser|org/gnome/nautilus/window-state|org/gnome/shell/world-clocks|org/gnome/software|org/gnome/papers|org/gnome/calendar|org/gnome/desktop/app-folders|org/gtk/gtk4/settings/file-chooser|apps/update-manager|com/ubuntu/update-notifier)'

log "dconf (GNOME settings, keybindings, screenshot bindings)"
dconf dump / | awk -v ex="$DCONF_EXCLUDE" '
  /^\[/ { p = substr($0, 2, length($0) - 2); skip = (p ~ ex) }
  !skip
' | cat -s > "$REPO/desktop/dconf.ini"

log "GNOME shell extensions"
{
  echo "# enabled:"
  gsettings get org.gnome.shell enabled-extensions
  # Worth recording: GSConnect must stay off or it fights kdeconnect-sms for
  # the phone, and a capture that only lists "enabled" loses that.
  echo "# disabled:"
  gsettings get org.gnome.shell disabled-extensions
  echo "# installed locally:"
  ls -1 "$HOME/.local/share/gnome-shell/extensions" 2>/dev/null || true
} > "$REPO/packages/gnome-extensions.txt"

# QuickCap is hand-written and lives nowhere else — vendor the source.
for ext in "$HOME/.local/share/gnome-shell/extensions"/*; do
  [ -d "$ext" ] || continue
  name="$(basename "$ext")"
  rm -rf "$REPO/gnome-extensions/$name"
  mkdir -p "$REPO/gnome-extensions/$name"
  # gschemas.compiled is a build artefact; restore-desktop.sh regenerates it.
  rsync -a --exclude 'gschemas.compiled' --exclude '*.bak*' "$ext/" "$REPO/gnome-extensions/$name/"
  echo "  vendored $name"
done

# ── autostart + user timers ─────────────────────────────────
log "Autostart entries + systemd user units"
rm -f "$REPO"/desktop/autostart/*.desktop
cp -f "$HOME/.config/autostart/"*.desktop "$REPO/desktop/autostart/" 2>/dev/null || true
rm -f "$REPO"/desktop/systemd/*.service "$REPO"/desktop/systemd/*.timer
cp -f "$HOME/.config/systemd/user/"*.{service,timer} "$REPO/desktop/systemd/" 2>/dev/null || true

# ── Qt/KDE app theming ──────────────────────────────────────
# Kirigami apps (kdeconnect-sms) ignore the GTK palette and default to a light
# theme. kdeglobals supplies the colours; qt-theme.conf selects the style that
# reads them. Unlike desktop/dotfiles/, these ARE applied by restore-desktop.sh.
log "Qt theme (dark Kirigami/KDE apps)"
cp -f "$HOME/.config/kdeglobals" "$REPO/desktop/qt/kdeglobals" 2>/dev/null || true
cp -f "$HOME/.config/environment.d/qt-theme.conf" "$REPO/desktop/qt/qt-theme.conf" 2>/dev/null || true

# ── dotfiles (snapshot only) ────────────────────────────────
# NOT written over the repo's config.fish / starship.toml. Those are curated
# installer inputs — config.fish there handles oh-my-posh as well as starship,
# which the live file does not. This is a snapshot so you can diff the drift:
#   diff desktop/dotfiles/config.fish config.fish
log "Shell dotfiles (snapshot)"
cp -f "$HOME/.config/fish/config.fish" "$REPO/desktop/dotfiles/config.fish"
cp -f "$HOME/.config/starship.toml"    "$REPO/desktop/dotfiles/starship.toml" 2>/dev/null || true
cp -f "$HOME/.config/oh-my-posh/theme.omp.json" "$REPO/desktop/dotfiles/theme.omp.json" 2>/dev/null || true

# ── Claude Code config (non-secret) ─────────────────────────
# ~/.claude.json and ~/.claude/.credentials.json hold OAuth tokens and MCP
# server secrets — those go through backup-secrets.sh's encrypted bundle, NOT
# here. This is only the plaintext-safe config: permissions, plugin
# marketplaces. ~/.claude/agents/* are symlinks into spark-agents, already
# version controlled there, so there is nothing to snapshot.
log "Claude Code config (settings + plugin marketplaces)"
cp -f "$HOME/.claude/settings.json"       "$REPO/desktop/dotfiles/claude/settings.json"       2>/dev/null || true
cp -f "$HOME/.claude/settings.local.json" "$REPO/desktop/dotfiles/claude/settings.local.json" 2>/dev/null || true
cp -f "$HOME/.claude/plugins/known_marketplaces.json" "$REPO/desktop/dotfiles/claude/known_marketplaces.json" 2>/dev/null || true

# ── hand-written scripts ────────────────────────────────────
log "Hand-written scripts (~/bin, ~/.local/bin, ~/scripts)"
rm -f "$REPO"/bin/*.bak* "$REPO"/local-bin/*.bak* 2>/dev/null || true
mkdir -p "$REPO/local-bin"
for f in "$HOME"/bin/*; do
  [ -f "$f" ] || continue
  cp -f "$f" "$REPO/bin/$(basename "$f")"
done
# ~/.local/bin also holds installed binaries and fnm's version symlinks — take
# only regular files `file` identifies as a script, skip stray .bak copies.
for f in "$HOME"/.local/bin/*; do
  [ -f "$f" ] || continue
  case "$(basename "$f")" in *.bak*) continue ;; esac
  file -b "$f" | grep -qi 'script' || continue
  cp -f "$f" "$REPO/local-bin/$(basename "$f")"
done
cp -f "$HOME/scripts/screenshot.js" "$REPO/bin/screenshot.js" 2>/dev/null || true
chmod +x "$REPO"/bin/* "$REPO"/local-bin/* 2>/dev/null || true

# ── package inventories ─────────────────────────────────────
log "Package inventories"
apt-mark showmanual | sort -u                                   > "$REPO/packages/apt-manual.txt"
snap list 2>/dev/null | awk 'NR>1 {print $1}' | sort -u          > "$REPO/packages/snaps.txt"
flatpak list --app --columns=application 2>/dev/null | sort -u   > "$REPO/packages/flatpaks.txt"
# npm globals need fnm's node on PATH; a bare non-login shell won't have it.
export PATH="$HOME/.local/share/fnm:$PATH"
eval "$(fnm env 2>/dev/null || true)" 2>/dev/null || true
# Strip the tree glyphs and the trailing @version, keeping any @scope/ prefix.
npm ls -g --depth=0 2>/dev/null | tail -n +2 \
  | sed -E 's/^[^@a-zA-Z]*//; s/@[^@]+$//' \
  | grep -v '^$' | sort -u                                       > "$REPO/packages/npm-global.txt"

log "✅ Captured into $REPO — review with 'git diff', then commit."
