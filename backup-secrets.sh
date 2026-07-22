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
# Sweep the whole home directory, not just ~/projects — repos cloned elsewhere
# hold real .env files too, and they are the ones nobody remembers.
( cd "$HOME"
  find . -name ".env*" -type f \
    -not -path '*/node_modules/*' -not -path '*/.next/*' \
    -not -path './.cache/*' -not -path './.npm/*' -not -path './.claude/plugins/*' | while read -r f; do
    mkdir -p "$TMP/env/$(dirname "$f")"; cp "$f" "$TMP/env/$f"
  done )

echo "Collecting token/config files..."
for f in ~/.npmrc ~/.config/gh/hosts.yml ~/.git-credentials ~/.aws/credentials \
         ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub ~/.ssh/id_rsa ~/.ssh/id_rsa.pub \
         ~/.claude.json ~/.claude/.credentials.json ~/.docker/config.json ~/.gitconfig ~/.config/fish/secrets.fish \
         ~/.config/rclone/rclone.conf; do
  if [ -e "$f" ]; then
    rel="${f#$HOME/}"; mkdir -p "$TMP/home/$(dirname "$rel")"; cp "$f" "$TMP/home/$rel"
  fi
done

# Credential files that are not .env and not on the list above. OAuth client
# secrets and service-account keys sit loose in $HOME with ordinary .json names,
# so a fixed list misses them: gcp-oauth.keys.json was found on the old machine
# only because a final sweep asked what was left over.
echo "Collecting loose credential JSON in \$HOME..."
shopt -s nullglob
seen=""
for f in "$HOME"/*oauth*.json "$HOME"/*service-account*.json "$HOME"/*credentials*.json "$HOME"/*.keys.json; do
  [ -f "$f" ] || continue
  b="$(basename "$f")"
  case " $seen " in *" $b "*) continue;; esac   # globs overlap; do not report twice
  seen="$seen $b"
  mkdir -p "$TMP/home"; cp "$f" "$TMP/home/$b"
  echo "   + $b"
done
shopt -u nullglob

echo "Encrypting (you'll be asked for a passphrase — REMEMBER IT)..."
# Write the tarball to a file FIRST. Piping tar into gpg means that if gpg ever
# reads its passphrase from stdin it silently eats the archive instead.
TARBALL="$TMP.tar.gz"
tar -czf "$TARBALL" -C "$TMP" .
if ! gpg -c --cipher-algo AES256 --yes -o "$OUT" "$TARBALL"; then
  echo "gpg prompt failed, retrying with loopback pinentry..."
  rm -f "$OUT"
  gpg -c --cipher-algo AES256 --pinentry-mode loopback --yes -o "$OUT" "$TARBALL"
fi
shred -u "$TARBALL" 2>/dev/null || rm -f "$TARBALL"

# never ship an empty/failed bundle
if [ ! -s "$OUT" ]; then
  echo "ERROR: backup is empty. NOT overwriting anything. Aborting."
  rm -f "$OUT"; exit 1
fi

echo
echo "Verifying the bundle actually opens (enter the SAME passphrase again)..."
COUNT=$(gpg -d "$OUT" 2>/dev/null | tar -tzf - 2>/dev/null | grep -c '\.env' || echo 0)
EXPECT=$(find "$HOME" -name '.env*' -type f -not -path '*/node_modules/*' -not -path '*/.next/*' \
  -not -path "$HOME/.cache/*" -not -path "$HOME/.npm/*" -not -path "$HOME/.claude/plugins/*" 2>/dev/null | wc -l)
echo "   .env files in backup: $COUNT   (expected $EXPECT)"
if [ "$COUNT" -eq 0 ]; then
  echo "   !! VERIFICATION FAILED - the bundle did not decrypt. Do NOT rely on it."
  exit 1
elif [ "$COUNT" -lt "$EXPECT" ]; then
  echo "   !! WARNING: fewer files than expected. Check before relying on it."
else
  echo "   OK - bundle verified."
fi

echo
echo "✅ Encrypted secrets backup created:"
echo "   $OUT"
echo "Now copy it somewhere safe (Google Drive, USB, or Bitwarden attachment)."
echo "On the new Ubuntu, run:  bash restore-secrets.sh $OUT   (AFTER setup.sh clones your projects)"
