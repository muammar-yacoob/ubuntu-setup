#!/usr/bin/env bash
# Daily one-way backup of everything needed to rebuild this dev machine.
#
# sparkgames-backup.sh already covers ~/SparkGames (the business documents).
# This covers the developer side, which was not backed up at all: gitignored
# .env files, SSH keys, CLI auth, Claude agents/memory/scheduled tasks. On a
# temporary laptop none of that survives the machine, and most of it cannot be
# regenerated - the .env files in particular exist ONLY on local disk because
# every one of them is gitignored.
#
# Copy, not sync: nothing on Drive is ever deleted by this script. That means
# a file deleted locally is retained remotely, which is the behaviour you want
# for secrets and the behaviour you must remember when reading the remote.
#
# Deliberately NOT backed up: ~/.claude/projects/**/*.jsonl (1.4 GB of session
# transcripts), telemetry, caches, node_modules, ~/.bun (120 MB, reinstallable).
set -uo pipefail

RCLONE=/home/spark/.local/bin/rclone
DEST="gdrive:Backups/laptop"
LOG=/home/spark/logs/dev-machine-backup.log
mkdir -p "$(dirname "$LOG")"

log() { echo "$(date -Is) $*" >> "$LOG"; }
copy() { # copy <label> <src> [extra rclone args...]
  local label=$1 src=$2; shift 2
  [ -e "$src" ] || { log "SKIP $label (missing: $src)"; return 0; }
  "$RCLONE" copy "$src" "$DEST/$label" "$@" \
    --transfers 4 --checkers 8 --log-file "$LOG" --log-level INFO
  log "done $label rc=$?"
}

log "=== start ==="

# Gitignored env files across every project. The single biggest loss risk.
# --filter, not --include + --exclude: rclone parses those two in an
# indeterminate order, so an earlier attempt silently ignored the .example
# exclusion and shipped template files alongside the real secrets. Filter
# rules are evaluated strictly top to bottom, so the exclusions must come
# first.
copy project-envs-current /home/spark/projects \
  --filter '- **/node_modules/**' \
  --filter '- **/.next/**' \
  --filter '- **/*.example' \
  --filter '+ **/.env' \
  --filter '+ **/.env.*' \
  --filter '- *' \
  --max-depth 4

# Credentials and keys.
copy secrets-backup /home/spark/.secrets-backup
copy ssh           /home/spark/.ssh

# CLI auth. rclone.conf first - without it the new machine cannot reach this
# backup at all, which would be a genuinely circular problem.
copy config/rclone       /home/spark/.config/rclone
copy config/gh           /home/spark/.config/gh
copy config/vercel       /home/spark/.local/share/com.vercel.cli
copy config/fish         /home/spark/.config/fish
copy config/systemd-user /home/spark/.config/systemd/user

# Claude: the hand-written parts only. agents/ and scheduled-tasks/ are
# authored, and the memory dirs accumulate findings that are expensive to
# rediscover. Transcripts are excluded by the include filter below.
# --copy-links: every file in ~/.claude/agents is a symlink into
# projects/spark-agents/agents/, and rclone skips symlinks by default -
# silently, reporting "nothing to transfer" and exit 0. The backup looked
# like it was working and was capturing zero bytes.
copy claude/agents          /home/spark/.claude/agents --copy-links
copy claude/scheduled-tasks /home/spark/.claude/scheduled-tasks
copy claude/memory          /home/spark/.claude/projects --include '*/memory/**'
copy claude                 /home/spark/.claude.json
copy .                      /home/spark/.gitconfig
copy bin                    /home/spark/bin

crontab -l > /tmp/crontab.bak 2>/dev/null && copy . /tmp/crontab.bak && rm -f /tmp/crontab.bak

log "=== finished ==="
