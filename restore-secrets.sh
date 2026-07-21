#!/usr/bin/env bash
# ============================================================
#  RUN ON THE NEW UBUNTU, *AFTER* setup.sh has cloned your projects.
#  Decrypts the backup and drops .env files + tokens back into place.
#     bash restore-secrets.sh ~/secrets-backup-YYYYMMDD.tar.gz.gpg
# ============================================================
set -euo pipefail

# gpg needs a TTY for the passphrase prompt, or it dies with
# "Inappropriate ioctl for device" under WSL, ssh and most non-login shells.
export GPG_TTY="$(tty 2>/dev/null || echo /dev/tty)"
gpgconf --launch gpg-agent 2>/dev/null || true

ENC="${1:?usage: restore-secrets.sh <secrets-backup.tar.gz.gpg>}"
[ -f "$ENC" ] || { echo "File not found: $ENC"; exit 1; }

# Guard against a glob passing several backups: $1 would silently be the
# alphabetically-first, which is the OLDEST. Refuse rather than restore stale secrets.
if [ "$#" -gt 1 ]; then
  echo "ERROR: $# files given. Pass ONE backup explicitly, not a wildcard:"
  for f in "$@"; do echo "   $f"; done
  echo "The newest is usually the one you want."
  exit 1
fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "Decrypting (enter the passphrase you set)..."
if ! gpg -d "$ENC" 2>/dev/null | tar -xzf - -C "$TMP" 2>/dev/null; then
  echo "Prompt failed, retrying with loopback pinentry..."
  rm -rf "${TMP:?}"/*
  gpg -d --pinentry-mode loopback "$ENC" | tar -xzf - -C "$TMP"
fi
if [ -z "$(ls -A "$TMP" 2>/dev/null)" ]; then
  echo "ERROR: nothing was decrypted. Wrong passphrase, or the archive is damaged."
  exit 1
fi
echo "   decrypted $(find "$TMP" -type f | wc -l) file(s)"

echo "Restoring project .env files into ~/projects ..."
[ -d "$TMP/env" ] && cp -rn "$TMP/env/." "$HOME/projects/" 2>/dev/null || true

echo "Restoring token/config files into ~/ ..."
[ -d "$TMP/home" ] && cp -rn "$TMP/home/." "$HOME/" 2>/dev/null || true

# fix ssh perms
chmod 700 "$HOME/.ssh" 2>/dev/null || true
chmod 600 "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa" 2>/dev/null || true

echo
echo "Restored .env files: $(find "$HOME/projects" -name '.env*' -type f -not -path '*/node_modules/*' 2>/dev/null | wc -l)"
echo "✅ Done. Verify: ls ~/projects/*/.env  and  ssh -T git@github.com"
echo "   Note: cp -n never overwrites, so any .env already present was left alone."
