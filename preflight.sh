#!/usr/bin/env bash
# ============================================================
#  PREFLIGHT — run on the OLD machine, before you wipe anything.
#  Read-only. Changes nothing. Prints a GO / NO-GO verdict.
#     bash preflight.sh
# ============================================================
set -uo pipefail

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; CYN=$'\033[1;36m'; OFF=$'\033[0m'
BLOCKERS=0; WARNINGS=0
sec(){ printf "\n${CYN}▶ %s${OFF}\n" "$1"; }
bad(){ printf "  ${RED}✗ %s${OFF}\n" "$1"; BLOCKERS=$((BLOCKERS+1)); }
warn(){ printf "  ${YEL}! %s${OFF}\n" "$1"; WARNINGS=$((WARNINGS+1)); }
ok(){ printf "  ${GRN}✓ %s${OFF}\n" "$1"; }

SEARCH_ROOT="${1:-$HOME}"
GH_USER="$(gh api user --jq .login 2>/dev/null || echo "")"

# ── 1. every git repo: is the work actually on a remote? ────
sec "Git repos under $SEARCH_ROOT"
# Skip vendored/third-party clones: they belong to someone else, and their
# "unpushed" commits are just upstream history you have no business pushing.
mapfile -t REPOS < <(find "$SEARCH_ROOT" -maxdepth 5 -type d -name .git \
  -not -path '*/node_modules/*' -not -path '*/.cache/*' \
  -not -path '*/.claude/plugins/*' -not -path '*/.vscode*/*' \
  -not -path '*/.local/share/*' -not -path '*/go/pkg/*' -not -path '*/.rustup/*' \
  2>/dev/null | sed 's#/\.git$##' | sort)
printf "  scanning %s repos...\n" "${#REPOS[@]}"

for d in "${REPOS[@]}"; do
  name="${d#$SEARCH_ROOT/}"
  remote=$(git -C "$d" remote get-url origin 2>/dev/null || echo "")
  # a remote you do not own is a third-party clone; nothing of yours to lose
  if [ -n "$remote" ] && [ -n "${GH_USER:-}" ]; then
    case "$remote" in
      *"$GH_USER"*) ;;
      *) continue ;;
    esac
  fi
  dirty=$(git -C "$d" status --porcelain 2>/dev/null | wc -l)
  stash=$(git -C "$d" stash list 2>/dev/null | wc -l)
  unpushed=$(git -C "$d" log --branches --not --remotes --oneline 2>/dev/null | wc -l)

  # no remote at all = the work exists ONLY on this disk
  if [ -z "$remote" ]; then
    bad "$name — NO REMOTE. This history exists only on this machine."
    continue
  fi
  [ "$unpushed" != "0" ] && bad "$name — $unpushed commit(s) never pushed"
  [ "$stash" != "0" ]    && bad "$name — $stash stash(es) (git push does NOT push stashes)"
  [ "$dirty" != "0" ]    && warn "$name — $dirty uncommitted file(s)"
done
[ "$BLOCKERS" = "0" ] && ok "every repo has a remote and is fully pushed"

# ── 2. loose files that live in no repo ─────────────────────
sec "Loose files in \$HOME (in no git repo)"
loose=$(find "$HOME" -maxdepth 1 -type f \
  \( -name '*.sh' -o -name '*.py' -o -name '*.md' -o -name '*.json' \) 2>/dev/null | wc -l)
if [ "$loose" -gt 0 ]; then
  warn "$loose loose script/config file(s) in ~ — not in any repo, will be lost"
  find "$HOME" -maxdepth 1 -type f \( -name '*.sh' -o -name '*.py' -o -name '*.md' -o -name '*.json' \) \
    2>/dev/null | head -8 | sed 's#^#      #'
  [ "$loose" -gt 8 ] && echo "      ... and $((loose-8)) more"
else
  ok "no loose scripts in ~"
fi

# ── 3. encrypted secrets bundle ─────────────────────────────
sec "Encrypted secrets bundle"
newest=$(ls -t "$HOME"/secrets-backup-*.tar.gz.gpg 2>/dev/null | head -1)
if [ -z "$newest" ]; then
  bad "no secrets bundle found — run: bash backup-secrets.sh"
else
  age=$(( ( $(date +%s) - $(stat -c %Y "$newest") ) / 86400 ))
  size=$(stat -c%s "$newest")
  ok "found $(basename "$newest") (${size} bytes, ${age} day(s) old)"
  [ "$size" -lt 1000 ] && bad "bundle is suspiciously small — likely a failed run"
  [ "$age" -gt 3 ] && warn "bundle is ${age} days old — re-run backup-secrets.sh to catch new .env files"

  envs=$(find "$HOME/projects" -name '.env*' -type f -not -path '*/node_modules/*' 2>/dev/null | wc -l)
  echo "      .env files on disk now: $envs"
  echo "      verify it opens with:  gpg -d $newest 2>/dev/null | tar -tzf - | grep -c '\\.env'"
  warn "bundle NOT auto-verified — only you can enter the passphrase. Run the line above."
fi

# ── 4. is the bundle somewhere off this machine? ────────────
sec "Bundle copied off this machine?"
found_offsite=0
for m in /mnt/g /mnt/d /mnt/e /media/* /mnt/c/Users/*/"Google Drive"; do
  [ -d "$m" ] || continue
  if find "$m" -maxdepth 3 -name 'secrets-backup-*.gpg' 2>/dev/null | grep -q .; then
    ok "copy found under $m"; found_offsite=1; break
  fi
done
if [ "$found_offsite" = "0" ]; then
  warn "no copy found on any MOUNTED drive"
  echo "      If your cloud drive is not mounted here, this check cannot see it."
  echo "      Under WSL:  sudo mkdir -p /mnt/g && sudo mount -t drvfs G: /mnt/g"
  echo "      Then confirm the file is listed in your cloud folder before wiping."
fi

# ── 5. verdict ──────────────────────────────────────────────
printf "\n${CYN}════════════════════════════════════════${OFF}\n"
if [ "$BLOCKERS" -gt 0 ]; then
  printf "${RED}  NO-GO — %s blocker(s), %s warning(s)${OFF}\n" "$BLOCKERS" "$WARNINGS"
  printf "  Fix the ✗ items before wiping anything.\n"
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  printf "${YEL}  GO (with %s warning(s))${OFF}\n" "$WARNINGS"
  printf "  Nothing will be lost, but review the ! items.\n"
else
  printf "${GRN}  GO — everything is backed up.${OFF}\n"
fi
printf "${CYN}════════════════════════════════════════${OFF}\n"
printf "\n  Still manual: Drive/Dropbox says \"up to date\", browser passwords\n"
printf "  exported to a password manager, and any licence keys noted.\n\n"
