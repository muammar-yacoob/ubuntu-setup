#!/usr/bin/env bash
# Restore Claude Code conversations copied off the old Windows machine.
#
#   bash restore-sessions.sh ~/gdrive/claude-sessions-20260722
#
# Claude Code stores each conversation as a .jsonl inside a folder named after the
# working directory it ran in, with every non-alphanumeric character replaced by a
# dash. A transcript recorded under C:\Users\muamm lives in "C--Users-muamm", which
# this machine will never look at. The folders have to be renamed to their Linux
# equivalents or `claude --resume` will show nothing.
set -euo pipefail

SRC="${1:-}"
DEST="$HOME/.claude/projects"
HOME_TAG="${HOME//\//-}"          # /home/spark  ->  -home-spark

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
  echo "usage: bash restore-sessions.sh <path-to-claude-sessions-folder>"
  echo "  e.g. bash restore-sessions.sh ~/gdrive/claude-sessions-20260722"
  exit 1
fi

# Old Windows/WSL folder name -> the name this machine expects.
map_name() {
  local n="$1"
  case "$n" in
    # Windows home, plus any of its worktrees (C--Users-muamm--claude-worktrees-xyz)
    C--Users-muamm*)
      echo "${HOME_TAG}${n#C--Users-muamm}" ;;
    # WSL projects: \\wsl.localhost\Ubuntu-22.04\home\spark\projects\X  ->  ~/projects/X
    --wsl-localhost-Ubuntu-*-home-*-projects-*)
      echo "${HOME_TAG}-projects-${n#*-projects-}" ;;
    *)
      echo "$n" ;;
  esac
}

mkdir -p "$DEST"
restored=0
skipped=0

for dir in "$SRC"/*/; do
  [ -d "$dir" ] || continue
  old="$(basename "$dir")"
  [ "$old" = "subagents" ] && continue      # stray folder from an early partial copy
  new="$(map_name "$old")"
  mkdir -p "$DEST/$new"
  # -n never clobbers a conversation that already exists on this machine.
  cp -rn "$dir." "$DEST/$new/" 2>/dev/null || true
  n=$(find "$dir" -maxdepth 1 -name '*.jsonl' | wc -l)
  if [ "$old" != "$new" ]; then
    printf '  %-70s -> %s (%s)\n' "$old" "$new" "$n"
  else
    printf '  %-70s    (%s)\n' "$old" "$n"
  fi
  restored=$((restored + n))
done

echo
echo "Restored $restored conversations into $DEST"
echo
echo "Now run:  claude --resume    (from $HOME)"
echo
echo "Note: file paths inside the old transcripts are Windows paths (C:\\Users\\...)."
echo "The conversation reads back fine, but tell Claude the new path before it edits"
echo "anything, or point it at the repo under ~/projects."
