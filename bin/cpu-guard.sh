#!/bin/bash
# Kills Chrome renderer processes stuck above 90% CPU. Logs each kill.
LOG=~/.local/cpu-guard.log
THRESHOLD=80

ps -eo pid,%cpu,comm,args --no-headers | while read -r pid cpu comm args; do
  cpu_int=${cpu%.*}
  if [[ "$cpu_int" -ge "$THRESHOLD" ]] && [[ "$args" == *"--type=renderer"* ]] && [[ "$args" == *chrome* ]]; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') killing PID $pid (${cpu}% CPU): ${args:0:80}" >> "$LOG"
    kill -9 "$pid" 2>/dev/null
  fi
done
