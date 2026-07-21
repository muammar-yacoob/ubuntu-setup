#!/usr/bin/env bash
# ============================================================
#  DOCTOR — run on the NEW machine after setup.sh.
#  Read-only. Tells you what actually landed and what didn't.
#     bash doctor.sh
# ============================================================
set -uo pipefail

RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; CYN=$'\033[1;36m'; OFF=$'\033[0m'
MISSING=0
sec(){ printf "\n${CYN}▶ %s${OFF}\n" "$1"; }
chk(){ # chk <label> <command...>
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    printf "  ${GRN}✓${OFF} %-22s %s\n" "$label" "$("$@" 2>/dev/null | head -1 | cut -c1-46)"
  else
    printf "  ${RED}✗${OFF} %-22s MISSING\n" "$label"; MISSING=$((MISSING+1))
  fi
}

sec "Core tools"
chk git       git --version
chk gh        gh --version
chk docker    docker --version
chk fish      fish --version
chk starship  starship --version

sec "Runtimes"
chk node      node --version
chk npm       npm --version
chk bun       bun --version
chk python3   python3 --version

sec "CLIs installed via npm (the step that silently failed in v1)"
for c in claude vercel stripe neonctl pm2 gemini; do
  if command -v "$c" >/dev/null 2>&1; then
    printf "  ${GRN}✓${OFF} %s\n" "$c"
  else
    printf "  ${RED}✗${OFF} %-22s MISSING — run: npm i -g <pkg>\n" "$c"; MISSING=$((MISSING+1))
  fi
done

sec "GitHub auth"
if gh auth status >/dev/null 2>&1; then
  printf "  ${GRN}✓${OFF} authenticated as %s\n" "$(gh api user --jq .login 2>/dev/null)"
else
  printf "  ${RED}✗${OFF} not authenticated — run: gh auth login\n"; MISSING=$((MISSING+1))
fi

sec "Projects cloned"
if [ -d "$HOME/projects" ]; then
  n=$(find "$HOME/projects" -maxdepth 2 -name .git -type d 2>/dev/null | wc -l)
  printf "  ${GRN}✓${OFF} %s repo(s) in ~/projects\n" "$n"
else
  printf "  ${RED}✗${OFF} ~/projects does not exist\n"; MISSING=$((MISSING+1))
fi

sec "Secrets restored"
n=$(find "$HOME/projects" -name '.env*' -type f -not -path '*/node_modules/*' 2>/dev/null | wc -l)
if [ "$n" -gt 0 ]; then
  printf "  ${GRN}✓${OFF} %s .env file(s) present\n" "$n"
else
  printf "  ${YEL}!${OFF} no .env files — run: bash restore-secrets.sh ~/secrets-backup-*.gpg\n"
fi

sec "Shell + prompt"
[ "$(basename "${SHELL:-}")" = "fish" ] \
  && printf "  ${GRN}✓${OFF} default shell is fish\n" \
  || printf "  ${YEL}!${OFF} default shell is %s — run: chsh -s \$(command -v fish), then log out/in\n" "$(basename "${SHELL:-sh}")"
fc-list 2>/dev/null | grep -qi "nerd" \
  && printf "  ${GRN}✓${OFF} a Nerd Font is installed\n" \
  || printf "  ${YEL}!${OFF} no Nerd Font — starship glyphs will render as boxes\n"

sec "GPU video acceleration"
if command -v vainfo >/dev/null 2>&1; then
  if vainfo 2>/dev/null | grep -q VAProfile; then
    printf "  ${GRN}✓${OFF} VA-API working (%s)\n" "$(vainfo 2>/dev/null | grep -m1 'Driver version' | cut -c1-42)"
  else
    printf "  ${YEL}!${OFF} vainfo present but no profiles — ffmpeg will fall back to CPU\n"
  fi
else
  printf "  ${YEL}!${OFF} vainfo not installed\n"
fi

printf "\n${CYN}════════════════════════════════════════${OFF}\n"
if [ "$MISSING" = "0" ]; then
  printf "${GRN}  All green. You're set up.${OFF}\n"
else
  printf "${YEL}  %s item(s) missing — setup.sh is idempotent, just re-run it.${OFF}\n" "$MISSING"
fi
printf "${CYN}════════════════════════════════════════${OFF}\n\n"
