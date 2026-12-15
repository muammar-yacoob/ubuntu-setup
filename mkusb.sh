#!/usr/bin/env bash
# ============================================================
#  mkusb.sh — ZERO-TOUCH Ubuntu 24.04 autoinstall USB builder
#
#  Builds a USB that, when booted on the target machine:
#    1. WIPES the internal disk (Windows and all) with no questions
#    2. Installs Ubuntu 24.04 LTS (user: spark, host: x1, pw: spark)
#    3. UK locale/keyboard/timezone, codecs + drivers
#    4. On first login, auto-opens a terminal that clones this repo
#       and runs setup.sh (fish, Node, Bun, Claude Code, configs,
#       Drive restore, repo clones — the lot)
#
#  Usage (on any existing Ubuntu box with the USB plugged in):
#     bash mkusb.sh /dev/sdX        # e.g. /dev/sdb — the USB stick
#
#  Needs ~18GB free in $HOME for ISO + extract + repack.
# ============================================================
set -euo pipefail

DEV="${1:?usage: bash mkusb.sh /dev/sdX   (find it with: lsblk)}"
URL="https://releases.ubuntu.com/24.04/ubuntu-24.04.5.1-desktop-amd64.iso"
ISO_SIZE=6250332160
WORK="$HOME/mkusb-work"
ISO="$WORK/ubuntu.iso"
OUT="$WORK/spark-x1-auto.iso"
REPO_URL="https://github.com/muammar-yacoob/ubuntu-setup.git"

log(){ printf "\n\033[1;36m▶ %s\033[0m\n" "$1"; }

# ── safety: refuse to write to a non-removable disk ──────────
BASE="$(basename "$DEV")"
[ -b "$DEV" ] || { echo "!! $DEV is not a block device"; exit 1; }
[ "$(cat /sys/block/$BASE/removable 2>/dev/null)" = "1" ] || {
  echo "!! $DEV is NOT a removable drive. Refusing — that's how disks die."; exit 1; }
MODEL="$(lsblk -ndo MODEL "$DEV" | xargs || true)"
echo "Target USB: $DEV ($MODEL) — EVERYTHING ON IT WILL BE ERASED in 5s (Ctrl+C to abort)"
sleep 5

# ── deps ─────────────────────────────────────────────────────
log "Installing build deps (xorriso, wget)"
command -v xorriso >/dev/null && command -v wget >/dev/null || \
  { sudo apt-get update -qq; sudo apt-get install -y -qq xorriso wget; }

mkdir -p "$WORK"

# ── ISO ──────────────────────────────────────────────────────
if [ -f "$ISO" ] && [ "$(stat -c%s "$ISO")" = "$ISO_SIZE" ]; then
  log "ISO already downloaded"
else
  log "Downloading Ubuntu 24.04.5.1 (~5.8GB)"
  wget -O "$ISO" "$URL"
  [ "$(stat -c%s "$ISO")" = "$ISO_SIZE" ] || { echo "!! bad download size"; exit 1; }
fi

# ── extract ──────────────────────────────────────────────────
log "Extracting ISO"
rm -rf "$WORK/iso"
xorriso -osirrox on -indev "$ISO" -extract / "$WORK/iso" 2>/dev/null
chmod -R u+w "$WORK/iso"

# ── autoinstall seed ─────────────────────────────────────────
log "Writing autoinstall seed (nocloud)"
mkdir -p "$WORK/iso/nocloud"
HASH="$(openssl passwd -6 'spark')"

cat > "$WORK/iso/nocloud/user-data" <<EOF
#cloud-config
autoinstall:
  version: 1
  interactive-sections: []
  locale: en_GB.UTF-8
  keyboard:
    layout: gb
  timezone: Europe/London
  source:
    id: ubuntu-desktop
    search_drivers: false
  updates: security
  identity:
    realname: Spark
    hostname: x1
    username: spark
    password: '$HASH'
  storage:
    layout:
      name: direct
      match:
        size: largest
  late-commands:
    - cp -r /cdrom/nocloud/ubuntu-setup /target/home/spark/ubuntu-setup || true
    - mkdir -p /target/home/spark/.config/autostart || true
    - cp /cdrom/nocloud/spark-setup.desktop /target/home/spark/.config/autostart/ || true
    - cp /cdrom/nocloud/firstboot.sh /target/home/spark/firstboot.sh || true
    - chown -R 1000:1000 /target/home/spark || true
    - curtin in-target -- rm -f /etc/xdg/autostart/gnome-initial-setup-first-login.desktop /usr/share/applications/gnome-initial-setup.desktop || true
  shutdown: reboot
EOF
touch "$WORK/iso/nocloud/meta-data"

cat > "$WORK/iso/nocloud/firstboot.sh" <<EOF
#!/bin/bash
# First-login bootstrap: wait for network, then run setup.sh
until ping -c1 -W2 github.com >/dev/null 2>&1; do
  echo "No internet. Connect to Wi-Fi (top-right menu) — retrying in 5s..."
  sleep 5
done
cd /home/spark
[ -d ubuntu-setup ] || git clone $REPO_URL
cd ubuntu-setup
command -v git >/dev/null && git pull --ff-only || true
bash setup.sh
rm -f /home/spark/.config/autostart/spark-setup.desktop
echo; echo "=== Setup finished. Change your password NOW:  passwd ==="
exec bash
EOF

cat > "$WORK/iso/nocloud/spark-setup.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Spark Setup
Exec=gnome-terminal -- bash /home/spark/firstboot.sh
X-GNOME-Autostart-enabled=true
EOF

# Bundle this repo into the ISO so the install itself needs NO network
log "Bundling ubuntu-setup repo into the ISO"
rm -rf "$WORK/iso/nocloud/ubuntu-setup"
git clone --depth 1 "$REPO_URL" "$WORK/iso/nocloud/ubuntu-setup" 2>/dev/null || \
  cp -r "$(cd "$(dirname "$0")" && pwd)" "$WORK/iso/nocloud/ubuntu-setup"

# ── grub: force autoinstall, no menu wait ────────────────────
log "Patching grub for unattended boot"
GRUB="$WORK/iso/boot/grub/grub.cfg"
sed -i "s|---|autoinstall ds=nocloud\\\\;s=/cdrom/nocloud/ ---|" "$GRUB"
sed -i "s|set timeout=30|set timeout=1|" "$GRUB"
grep -q autoinstall "$GRUB" || { echo "!! grub patch failed"; exit 1; }

# ── repack ───────────────────────────────────────────────────
log "Repacking ISO (preserving UEFI/BIOS boot)"
xorriso -indev "$ISO" -report_el_torito as_mkisofs > "$WORK/opts.txt" 2>/dev/null
rm -f "$OUT"
eval "xorriso -as mkisofs $(tr '\n' ' ' < "$WORK/opts.txt") -o '$OUT' '$WORK/iso'"
[ -f "$OUT" ] || { echo "!! repack failed"; exit 1; }

# ── flash ────────────────────────────────────────────────────
log "Flashing to $DEV"
for p in "$DEV"?*; do sudo umount "$p" 2>/dev/null || true; done
sudo dd if="$OUT" of="$DEV" bs=4M status=progress conv=fsync

log "✅ DONE — USB is a zero-touch installer"
cat <<'NEXT'
  1. Plug USB into the X1
  2. Power on, mash Enter at the ThinkPad logo, then F12
  3. Pick the SanDisk USB
  4. WALK AWAY. It wipes Windows, installs Ubuntu, reboots itself.
  5. Log in:  user "spark"  password "spark"
  6. A terminal opens by itself and runs the full setup
     (gh auth + rclone Drive auth will each pop a browser login)
  7. CHANGE YOUR PASSWORD:  passwd
  Note: disk is NOT encrypted (zero-touch can't set a passphrase).
NEXT
