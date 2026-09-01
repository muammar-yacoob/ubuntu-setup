#!/bin/bash
# resource-watchdog - kill the top offender when the SYSTEM crosses a threshold.
# Per-process scan uses bash builtins only (no forks), so the watchdog is not
# itself a load source. Config: ~/.config/resource-watchdog.conf
set -uo pipefail

CONF="${HOME}/.config/resource-watchdog.conf"
LOG="${HOME}/.local/state/resource-watchdog/watchdog.log"
[[ -r "$CONF" ]] && . "$CONF"

: "${CPU_THRESHOLD:=85}"; : "${MEM_THRESHOLD:=85}"; : "${SAMPLE_SECS:=10}"
: "${MIN_CPU_SHARE:=25}"; : "${MIN_MEM_SHARE:=5}"; : "${MIN_AGE_SECS:=120}"
: "${GRACE_SECS:=5}"; : "${DRY_RUN:=0}"; : "${PROTECT_RE:=claude-desktop}"

mkdir -p "${LOG%/*}"
log() { printf '%s %s\n' "$(printf '%(%F %T)T' -1)" "$*" >> "$LOG"; }

TICKS=$(getconf CLK_TCK); PAGE_KB=$(( $(getconf PAGESIZE) / 1024 )); SELF=$$
MEMTOTAL=0; BOOT=0
while read -r k v _; do [[ $k == MemTotal: ]] && { MEMTOTAL=$v; break; }; done < /proc/meminfo
while read -r k v;   do [[ $k == btime ]]    && { BOOT=$v; break; };     done < /proc/stat
(( MEMTOTAL > 0 )) || { log "ERROR: cannot read MemTotal"; exit 1; }

sys_cpu() { local _c u n s i w q sq st
  read -r _c u n s i w q sq st _ < /proc/stat
  echo $(( u+n+s+i+w+q+sq+st )) $(( i+w )); }

declare -A P0
snap_jiffies() { local d pid line rest; local -a f
  for d in /proc/[0-9]*; do
    pid=${d#/proc/}
    { read -r line < "$d/stat"; } 2>/dev/null || continue
    rest=${line##*') '}; read -ra f <<< "$rest"
    P0[$pid]=$(( ${f[11]:-0} + ${f[12]:-0} ))
  done; }

read -r s_tot0 s_idle0 <<< "$(sys_cpu)"
snap_jiffies
sleep "$SAMPLE_SECS"
read -r s_tot1 s_idle1 <<< "$(sys_cpu)"

d_tot=$(( s_tot1 - s_tot0 )); d_idle=$(( s_idle1 - s_idle0 ))
(( d_tot <= 0 )) && { log "ERROR: no CPU delta"; exit 0; }
cpu_pct=$(( (d_tot - d_idle) * 100 / d_tot ))

avail=0
while read -r k v _; do [[ $k == MemAvailable: ]] && { avail=$v; break; }; done < /proc/meminfo
mem_pct=$(( (MEMTOTAL - avail) * 100 / MEMTOTAL ))

trigger=""
(( mem_pct >= MEM_THRESHOLD )) && trigger="MEM"
[[ -z $trigger ]] && (( cpu_pct >= CPU_THRESHOLD )) && trigger="CPU"
if [[ -z $trigger ]]; then log "ok  cpu=${cpu_pct}% mem=${mem_pct}%"; exit 0; fi

read -r l1 l5 l15 _ < /proc/loadavg
log "TRIP ${trigger}  cpu=${cpu_pct}% mem=${mem_pct}%  load=${l1} ${l5} ${l15}"

NOW=$(printf '%(%s)T' -1)
best_pid=""; best_score=0; best_desc=""
for d in /proc/[0-9]*; do
  pid=${d#/proc/}
  (( pid == SELF || pid == 1 )) && continue
  [[ -O $d ]] || continue                                    # our uid only (builtin)
  { read -r line < "$d/stat"; } 2>/dev/null || continue
  rest=${line##*') '}; read -ra f <<< "$rest"

  (( NOW - BOOT - ${f[19]:-0} / TICKS < MIN_AGE_SECS )) && continue

  unset parts; mapfile -d '' -t parts < "$d/cmdline" 2>/dev/null || continue
  (( ${#parts[@]} )) || continue                             # kernel thread
  full="${parts[*]}"
  [[ $full =~ $PROTECT_RE ]] && continue

  if [[ $trigger == MEM ]]; then
    { read -r _sz res _ < "$d/statm"; } 2>/dev/null || continue
    rss_kb=$(( res * PAGE_KB )); score=$(( rss_kb * 100 / MEMTOTAL ))
    (( score < MIN_MEM_SHARE )) && continue
    desc="rss=$(( rss_kb / 1024 ))MB (${score}% of RAM)"
  else
    j0=${P0[$pid]:-}; [[ -z $j0 ]] && continue
    score=$(( ( ${f[11]:-0} + ${f[12]:-0} - j0 ) * 100 / (TICKS * SAMPLE_SECS) ))
    (( score < MIN_CPU_SHARE )) && continue
    desc="cpu=${score}% of one core"
  fi
  (( score > best_score )) && { best_score=$score; best_pid=$pid; best_desc="$desc | ${full:0:130}"; }
done

if [[ -z $best_pid ]]; then
  log "  no single offender above floor (cpu>=${MIN_CPU_SHARE}% / mem>=${MIN_MEM_SHARE}%) - load is diffuse, nothing killed"
  exit 0
fi
if (( DRY_RUN )); then log "  DRY_RUN would kill pid=$best_pid $best_desc"; exit 0; fi

log "  KILL pid=$best_pid $best_desc"
kill -TERM "$best_pid" 2>/dev/null
for ((i=0;i<GRACE_SECS;i++)); do kill -0 "$best_pid" 2>/dev/null || break; sleep 1; done
if kill -0 "$best_pid" 2>/dev/null; then kill -KILL "$best_pid" 2>/dev/null; log "  SIGKILL pid=$best_pid"
else log "  terminated pid=$best_pid"; fi
