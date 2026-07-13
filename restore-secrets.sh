#!/usr/bin/env bash
# ============================================================
#  RUN ON THE NEW UBUNTU, *AFTER* setup.sh has cloned your projects.
#  Decrypts the backup and drops .env files + tokens back into place.
#     bash restore-secrets.sh ~/secrets-backup-YYYYMMDD.tar.gz.gpg
# ============================================================
set -euo pipefail
ENC="${1:?usage: restore-secrets.sh <secrets-backup.tar.gz.gpg>}"
[ -f "$ENC" ] || { echo "File not found: $ENC"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "Decrypting (enter the passphrase you set)..."
gpg -d "$ENC" | tar -xzf - -C "$TMP"

echo "Restoring project .env files into ~/projects ..."
[ -d "$TMP/env" ] && cp -rn "$TMP/env/." "$HOME/projects/" 2>/dev/null || true

echo "Restoring token/config files into ~/ ..."
[ -d "$TMP/home" ] && cp -rn "$TMP/home/." "$HOME/" 2>/dev/null || true

# fix ssh perms
chmod 700 "$HOME/.ssh" 2>/dev/null || true
chmod 600 "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa" 2>/dev/null || true

echo "✅ Restored. Verify: ls ~/projects/*/.env  and  ssh -T git@github.com"
