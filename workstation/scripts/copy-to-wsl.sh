#!/bin/bash

# ── Colors ────────────────────────────────────────────────────────────────────
R="\e[31m" Y="\e[33m" G="\e[32m" C="\e[36m" W="\e[97m" DIM="\e[2m" X="\e[0m"

SRC=$(pwd); PROJECT=$(basename "$SRC"); DEST="$HOME/projects/$PROJECT"

# ── Helpers ───────────────────────────────────────────────────────────────────
abort()   { echo -e "${Y}Aborted.${X}"; exit 0; }
confirm() { read -r -p "$1" A; [[ "$A" =~ ^[Yy]$ ]] || abort; }
ask()     { read -r -p "$1" A; echo "$A"; }
git_wsl() { git -C "$DEST" "$@" 2>/dev/null; }
git_src() { git -C "$SRC"  "$@" 2>/dev/null; }
count()   { echo "$1" | wc -l | tr -d ' '; }

# ── Sanity check ──────────────────────────────────────────────────────────────
[[ "$SRC" == /mnt/* ]] || { echo -e "${R}Error:${X} Run this from a Windows project folder (/mnt/d/...)"; exit 1; }

echo -e "\n${C}==============================${X}\n${W}  WSL Project Sync${X}\n${C}==============================${X}\n"

# ── Source info ───────────────────────────────────────────────────────────────
SRC_BRANCH=""; UNCOMMITTED=0; BEHIND=0; STASHES=0
if [ -d "$SRC/.git" ]; then
  SRC_BRANCH=$(git_src rev-parse --abbrev-ref HEAD || echo "")
  UNCOMMITTED=$(git_src status --porcelain | wc -l | tr -d ' ')
  STASHES=$(git_src stash list | wc -l | tr -d ' ')
  git_src status -sb | head -1 | grep -q "behind" && BEHIND=1
fi

echo -e "${DIM}Source:${X}  $SRC"
echo -e "${DIM}Branch:${X}  ${W}$SRC_BRANCH${X} ${DIM}($UNCOMMITTED uncommitted change(s))${X}"
[ "$BEHIND"  -gt 0 ] && echo -e "         ${Y}Behind remote -- consider pulling first.${X}"
[ "$STASHES" -gt 0 ] && echo -e "         ${Y}$STASHES stash(es) detected -- easy to forget once in WSL.${X}"
echo ""

# ── Destination info + safety checks ─────────────────────────────────────────
if [ -d "$DEST/.git" ]; then
  DEST_BRANCH=$(git_wsl rev-parse --abbrev-ref HEAD || echo "")
  DEST_UNCOMMITTED=$(git_wsl status --porcelain | wc -l | tr -d ' ')
  DEST_UNPUSHED=$(git_wsl rev-list origin/HEAD..HEAD --count || echo 0)

  echo -e "${DIM}Target:${X}  ~/projects/$PROJECT"
  [ "$DEST_BRANCH" != "$SRC_BRANCH" ] \
    && echo -e "         ${Y}On '$DEST_BRANCH' -- will be overwritten with '$SRC_BRANCH'${X}" \
    || echo -e "         ${DIM}Branch: $DEST_BRANCH${X}"

  if [ "$DEST_UNPUSHED" -gt 0 ]; then
    echo -e "\n  ${DIM}Checking remote...${X}"
    git_wsl fetch origin || true

    ON_REMOTE=$(git_wsl ls-remote --heads origin "$DEST_BRANCH" | wc -l | tr -d ' ')
    NOT_IN_MAIN=$(git_wsl log origin/main..HEAD --oneline | wc -l | tr -d ' ')

    if   [ "$ON_REMOTE" -eq 0 ] && [ "$NOT_IN_MAIN" -eq 0 ]; then
      echo -e "  ${G}'$DEST_BRANCH' was merged and deleted. All commits are in main.${X}\n"
      echo -e "  ${W}[1]${X} Switch WSL to main and pull ${G}(Recommended)${X}\n  ${W}[2]${X} Abort\n"
      CHOICE=$(ask "  Choice (1/2): ")
      [[ "$CHOICE" == "1" ]] || abort
      git_wsl checkout main; git_wsl pull origin main
      echo -e "  ${G}WSL is now on main and up to date.${X}\n"
      DEST_BRANCH=$(git_wsl rev-parse --abbrev-ref HEAD || echo "")
      DEST_UNCOMMITTED=$(git_wsl status --porcelain | wc -l | tr -d ' ')

    elif [ "$ON_REMOTE" -gt 0 ]; then
      echo -e "  ${Y}WSL has $DEST_UNPUSHED unpushed commit(s) on '$DEST_BRANCH':${X}"
      git_wsl log --oneline origin/HEAD..HEAD | sed 's/^/    /'
      echo -e "\n  ${Y}'$DEST_BRANCH' still exists on remote.${X}\n"
      echo -e "  ${W}[1]${X} Push to remote ${G}(Recommended)${X}\n  ${W}[2]${X} Overwrite ${R}(permanent)${X}\n  ${W}[3]${X} Abort\n"
      CHOICE=$(ask "  Choice (1/2/3): ")
      case "$CHOICE" in
        1) git_wsl push origin "$DEST_BRANCH"; echo -e "  ${G}Pushed.${X}\n" ;;
        2) [[ $(ask "  Type 'yes' to confirm: ") == "yes" ]] || abort ;;
        *) abort ;;
      esac

    else
      echo -e "  ${R}DANGER: WSL has $DEST_UNPUSHED unpushed commit(s) on '$DEST_BRANCH':${X}"
      git_wsl log --oneline origin/HEAD..HEAD | sed 's/^/    /'
      echo -e "\n  ${R}'$DEST_BRANCH' is gone from remote and commits are NOT in main. This work will be lost forever.${X}\n"
      [[ $(ask "  Type 'yes' to confirm permanent loss: ") == "yes" ]] || abort
    fi

  fi
  echo ""

else
  echo -e "${DIM}Target:${X}  ~/projects/$PROJECT ${DIM}(will be created)${X}\n"
fi

# ── Source uncommitted changes ────────────────────────────────────────────────
if [ "$UNCOMMITTED" -gt 0 ]; then
  echo -e "${Y}You have $UNCOMMITTED uncommitted change(s) in the source:${X}"
  [ "$UNCOMMITTED" -gt 20 ] \
    && echo -e "  ${W}[1]${X} Commit now ${DIM}($UNCOMMITTED files -- not recommended, do it properly in WSL)${X}\n  ${W}[2]${X} Copy as-is ${G}(Recommended)${X}" \
    || echo -e "  ${W}[1]${X} Commit now ${G}(Recommended)${X}\n  ${W}[2]${X} Copy as-is ${DIM}(uncommitted changes included)${X}"
  echo -e "  ${W}[3]${X} Abort\n"
  CHOICE=$(ask "  Choice (1/2/3): "); echo ""
  case "$CHOICE" in
    1)
      ENV_COUNT=$(git_src status --porcelain | grep -c '\.env' || echo 0)
      [ "$ENV_COUNT" -gt 0 ] && { echo -e "  ${Y}.env file(s) detected -- avoid committing secrets.${X}"; confirm "  Proceed anyway? (y/N) "; }
      MSG=$(ask "  Commit message (blank = 'chore: sync to WSL'): ")
      MSG=${MSG:-"chore: sync to WSL"}
      git_src add -A; git_src commit -m "$MSG"
      echo -e "  ${G}Committed.${X}\n"
      ;;
    2) ;;
    *) abort ;;
  esac
fi

# ── Copy ──────────────────────────────────────────────────────────────────────
echo ""
mkdir -p "$DEST"
rsync -a --info=progress2 --exclude='node_modules' --exclude='.next' "$SRC/" "$DEST/"
mv "$SRC" "${SRC}_wsl" 2>/dev/null || true
echo -e "\n${G}Copy complete!${X}\n"

# ── Bun install ───────────────────────────────────────────────────────────────
read -r -p "Run 'bun install' now? (Y/n) " RUN_BUN
if [[ ! "$RUN_BUN" =~ ^[Nn]$ ]]; then
  echo ""; cd "$DEST" && bun install
fi
echo -e "\n${G}Opening VS Code...${X}"
code "$DEST"
echo ""
