#!/usr/bin/env bash
# ============================================================
#  RUN THIS IN WSL *BEFORE* WIPING WINDOWS.
#  Bundles all gitignored secrets (.env files + tokens) into ONE
#  encrypted file. You choose the passphrase — it is never stored.
# ============================================================
set -euo pipefail

# gpg needs a TTY to prompt for the passphrase. Without this it dies with
# "Inappropriate ioctl for device" under WSL, ssh, and most non-login shells.
export GPG_TTY="$(tty 2>/dev/null || echo /dev/tty)"
gpgconf --launch gpg-agent 2>/dev/null || true

OUT="$HOME/secrets-backup-$(date +%Y%m%d).tar.gz.gpg"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "Collecting project .env files..."
if [ -d "$HOME/projects" ]; then
  ( cd "$HOME/projects"
    find . -maxdepth 3 -name ".env*" -type f | while read -r f; do
      mkdir -p "$TMP/env/$(dirname "$f")"; cp "$f" "$TMP/env/$f"
    done )
fi

echo "Collecting token/config files..."
for f in ~/.npmrc ~/.config/gh/hosts.yml ~/.git-credentials ~/.aws/credentials \
         ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub ~/.ssh/id_rsa ~/.ssh/id_rsa.pub \
         ~/.claude.json ~/.claude/.credentials.json ~/.docker/config.json ~/.gitconfig; do
  if [ -e "$f" ]; then
    rel="${f#$HOME/}"; mkdir -p "$TMP/home/$(dirname "$rel")"; cp "$f" "$TMP/home/$rel"
  fi
done

echo "Encrypting (you'll be asked for a passphrase — REMEMBER IT)..."
if ! tar -czf - -C "$TMP" . | gpg -c --cipher-algo AES256 -o "$OUT"; then
  echo "gpg prompt failed, retrying with loopback pinentry..."
  rm -f "$OUT"
  tar -czf - -C "$TMP" . | gpg -c --cipher-algo AES256 --pinentry-mode loopback -o "$OUT"
fi

# never ship an empty/failed bundle
if [ ! -s "$OUT" ]; then
  echo "ERROR: backup is empty. NOT overwriting anything. Aborting."
  rm -f "$OUT"; exit 1
fi

echo
echo "✅ Encrypted secrets backup created:"
echo "   $OUT"
echo "Now copy it somewhere safe (Google Drive, USB, or Bitwarden attachment)."
echo "On the new Ubuntu, run:  bash restore-secrets.sh $OUT   (AFTER setup.sh clones your projects)"
