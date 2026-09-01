#!/usr/bin/env bash
# Notifies on sustained high-CPU processes and kills orphaned dev servers left running unattended.
set -euo pipefail

NOTIFY_THRESHOLD=85
ORPHAN_MAX_AGE_MIN=120
DEV_SERVER_PATTERN='next dev|next-server|vite|nodemon|ts-node-dev|npm run dev|react-scripts start'

LOG_FILE="$HOME/.local/share/cpu-watchdog.log"

notify() {
  echo "$(date '+%F %T') $1" >> "$LOG_FILE"
}

# 1. Notify on any process pinned above threshold (e.g. a runaway Chrome tab).
while read -r pid pcpu comm; do
  [ "$pid" = "PID" ] && continue
  notify "PID $pid ($comm) is at ${pcpu}% CPU — check if it's stuck"
done < <(ps -eo pid,%cpu,comm --sort=-%cpu | awk -v t="$NOTIFY_THRESHOLD" 'NR==1 || $2+0 > t')

# 2. Auto-kill orphaned dev servers: reparented to init (PPID=1, terminal is gone) and old.
while read -r pid ppid etimes cmd; do
  [ "$ppid" != "1" ] && continue
  if echo "$cmd" | grep -qE "$DEV_SERVER_PATTERN"; then
    age_min=$(( etimes / 60 ))
    if [ "$age_min" -ge "$ORPHAN_MAX_AGE_MIN" ]; then
      kill "$pid" 2>/dev/null && notify "Killed orphaned dev server: PID $pid ($cmd), running ${age_min}min with no parent shell"
    fi
  fi
done < <(ps -eo pid,ppid,etimes,cmd --no-headers)
