#!/usr/bin/env bash
# Daily one-way backup of ~/SparkGames to Google Drive.
# Copy, not sync: nothing on Drive is ever deleted by this script.
set -uo pipefail
RCLONE=/home/spark/.local/bin/rclone
SRC=/home/spark/SparkGames
DEST="gdrive:PC Migration Backup/SparkGames-live"
LOG=/home/spark/logs/sparkgames-backup.log

echo "=== $(date -Is) start ===" >> "$LOG"
"$RCLONE" copy "$SRC" "$DEST" \
  --exclude 'node_modules/**' \
  --exclude '.git/**' \
  --exclude '.tmp.driveupload/**' \
  --transfers 4 --checkers 8 \
  --log-file "$LOG" --log-level INFO
rc=$?
echo "=== $(date -Is) finished rc=$rc ===" >> "$LOG"
exit $rc
