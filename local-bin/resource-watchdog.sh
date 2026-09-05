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
if [[ $trigger == MEM ]]; then FLOOR=$MIN_MEM_SHARE; else FLOOR=$MIN_CPU_SHARE; fi

# Score EVERY process, not only the ones we could kill. Two reasons, both
# learned the hard way:
#   - a storm we have no permission to kill (root, a container) still has to be
#     named in the log, otherwise the trip reads as "diffuse" and tells you
#     nothing about what actually burned the box;
#   - the age guard is a guard on KILLING, not on measuring. Applying it before
#     scoring made short-lived floods invisible - which is exactly the shape of
#     the worst offender there is, a `make -j` with no job limit spawning
#     hundreds of second-old compilers.
declare -A GSCORE GCOUNT
best_pid=""; best_score=0; best_desc=""      # top offender we may actually kill
top_score=0; top_desc=""; top_mine=0         # top offender overall, whoever owns it

for d in /proc/[0-9]*; do
  pid=${d#/proc/}
  (( pid == SELF || pid == 1 )) && continue
  { read -r line < "$d/stat"; } 2>/dev/null || continue
  rest=${line##*') '}; read -ra f <<< "$rest"

  unset parts; mapfile -d '' -t parts < "$d/cmdline" 2>/dev/null || continue
  (( ${#parts[@]} )) || continue                             # kernel thread
  full="${parts[*]}"

  if [[ $trigger == MEM ]]; then
    { read -r _sz res _ < "$d/statm"; } 2>/dev/null || continue
    rss_kb=$(( res * PAGE_KB )); score=$(( rss_kb * 100 / MEMTOTAL ))
    desc="rss=$(( rss_kb / 1024 ))MB (${score}% of RAM)"
  else
    # Absent from the first snapshot means born inside the sampling window, so
    # every jiffy it has is a jiffy it spent in that window.
    j0=${P0[$pid]:-0}
    score=$(( ( ${f[11]:-0} + ${f[12]:-0} - j0 ) * 100 / (TICKS * SAMPLE_SECS) ))
    desc="cpu=${score}% of one core"
  fi
  (( score <= 0 )) && continue

  # Aggregate by cgroup, so a container's 400 compilers read as one offender
  # rather than 400 processes each individually under the floor.
  cg=""; { read -r cg < "$d/cgroup"; } 2>/dev/null; cg=${cg#*::}; cg=${cg:-unknown}
  GSCORE[$cg]=$(( ${GSCORE[$cg]:-0} + score ))
  GCOUNT[$cg]=$(( ${GCOUNT[$cg]:-0} + 1 ))

  mine=0; [[ -O $d ]] && mine=1
  (( score > top_score )) && { top_score=$score; top_desc="$desc | ${full:0:130}"; top_mine=$mine; }

  (( mine )) || continue                                     # cannot signal it
  (( NOW - BOOT - ${f[19]:-0} / TICKS < MIN_AGE_SECS )) && continue
  [[ $full =~ $PROTECT_RE ]] && continue
  (( score < FLOOR )) && continue
  (( score > best_score )) && { best_score=$score; best_pid=$pid; best_desc="$desc | ${full:0:130}"; }
done

# Name the heaviest group whatever we decide to do next. On a diffuse trip this
# is the only line in the log with any diagnostic value.
top_cg=""; top_cg_score=0
for cg in "${!GSCORE[@]}"; do
  (( ${GSCORE[$cg]} > top_cg_score )) && { top_cg_score=${GSCORE[$cg]}; top_cg=$cg; }
done
[[ -n $top_cg ]] && log "  heaviest group: ${top_cg: -80} (${GCOUNT[$top_cg]} procs, ${top_cg_score}%)"

# Refuse to take it out on a bystander. If the biggest thing on the box is not
# ours to signal - root, or inside a container - then killing our own
# next-largest process destroys work and leaves the real load running exactly
# as it was. Say so and stop.
if (( top_score >= FLOOR && ! top_mine )); then
  log "  top offender is out of reach (not our uid): $top_desc"
  log "  leaving our own processes alone - killing a bystander would not help"
  exit 0
fi

if [[ -z $best_pid ]]; then
  log "  no killable offender above floor (cpu>=${MIN_CPU_SHARE}% / mem>=${MIN_MEM_SHARE}%) - nothing killed"
  exit 0
fi
if (( DRY_RUN )); then log "  DRY_RUN would kill pid=$best_pid $best_desc"; exit 0; fi

log "  KILL pid=$best_pid $best_desc"
kill -TERM "$best_pid" 2>/dev/null
for ((i=0;i<GRACE_SECS;i++)); do kill -0 "$best_pid" 2>/dev/null || break; sleep 1; done
if kill -0 "$best_pid" 2>/dev/null; then kill -KILL "$best_pid" 2>/dev/null; log "  SIGKILL pid=$best_pid"
else log "  terminated pid=$best_pid"; fi
