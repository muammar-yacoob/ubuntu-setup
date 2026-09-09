#!/usr/bin/env python3
"""
Structured resource snapshot, written once per watchdog tick.

This exists because resource-watchdog answers one question well ("is anything
big enough to kill?") and is silent on the one that actually explains a slow
box: *what is accumulating*. The failure mode here has never been a single
runaway process. It is N copies of the same modest thing -- one MCP server per
Claude session, one dev server per project -- each far below any sane kill
floor, together eating the machine. A watchdog that only records `ok cpu=18%`
throws that away every five minutes.

So this writes one JSON object per tick to snapshots.jsonl: sampled CPU (a
delta, never the lifetime average that made the old cpu-watchdog report `ps` at
800%), PSS rather than RSS (RSS double-counts shared pages -- it reported
Chrome at 6.3 GB when the honest figure was 3.0), per-family totals, and
duplicate command groups ranked by what they jointly cost.

  resource-snapshot.py            take one snapshot, append a line
  resource-snapshot.py --report   digest the recent history for a human
"""

from __future__ import annotations

import json
import os
import re
import sys
import time
from collections import defaultdict
from datetime import datetime, timedelta
from pathlib import Path

STATE = Path.home() / ".local/state/resource-watchdog"
SNAPSHOTS = STATE / "snapshots.jsonl"

SAMPLE_SECS = float(os.environ.get("SNAPSHOT_SAMPLE_SECS", "3"))
MAX_LINES = int(os.environ.get("SNAPSHOT_MAX_LINES", "3000"))  # ~10 days at 5 min

# A duplicate group is worth flagging once it is both numerous and expensive;
# three dev servers holding 60 MB between them is not news.
# Browsers and Electron apps fan out one process per tab or view. Twenty-four
# Chrome renderers is Chrome working correctly, not an accumulation, and
# alerting on it every five minutes would bury the thing worth reading.
MULTIPROCESS_BY_DESIGN = {"chrome", "claude-desktop"}

DUPE_MIN_COUNT = int(os.environ.get("SNAPSHOT_DUPE_MIN_COUNT", "3"))
DUPE_MIN_MB = int(os.environ.get("SNAPSHOT_DUPE_MIN_MB", "300"))
MEM_WARN_PCT = int(os.environ.get("SNAPSHOT_MEM_WARN_PCT", "80"))
SWAP_WARN_MB = int(os.environ.get("SNAPSHOT_SWAP_WARN_MB", "256"))
FAMILY_WARN_PCT = int(os.environ.get("SNAPSHOT_FAMILY_WARN_PCT", "25"))

HZ = os.sysconf("SC_CLK_TCK")
NCPU = os.cpu_count() or 1


# --------------------------------------------------------------------------
# /proc readers
# --------------------------------------------------------------------------

def read(path: str) -> str:
    try:
        with open(path, "r", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def meminfo() -> dict[str, int]:
    out = {}
    for line in read("/proc/meminfo").splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[1].isdigit():
            out[parts[0].rstrip(":")] = int(parts[1])  # kB
    return out


def cpu_totals() -> tuple[int, int]:
    """(total jiffies, idle jiffies) across all cores."""
    fields = read("/proc/stat").split("\n")[0].split()[1:]
    nums = [int(x) for x in fields if x.isdigit()]
    if len(nums) < 5:
        return 0, 0
    return sum(nums), nums[3] + nums[4]  # idle + iowait


def pids() -> list[int]:
    return [int(p) for p in os.listdir("/proc") if p.isdigit()]


def proc_jiffies(pid: int) -> int:
    stat = read(f"/proc/{pid}/stat")
    if not stat or ")" not in stat:
        return 0
    rest = stat[stat.rindex(")") + 2:].split()
    try:
        return int(rest[11]) + int(rest[12])  # utime + stime
    except (IndexError, ValueError):
        return 0


def proc_pss_kb(pid: int) -> int:
    """Proportional set size: shared pages divided among the processes sharing
    them. The only honest per-process figure when one app is 40 processes."""
    for line in read(f"/proc/{pid}/smaps_rollup").splitlines():
        if line.startswith("Pss:"):
            try:
                return int(line.split()[1])
            except (IndexError, ValueError):
                return 0
    return 0


def proc_cmd(pid: int) -> str:
    raw = read(f"/proc/{pid}/cmdline")
    # Chrome rewrites its own cmdline into one space-separated string with a
    # single trailing NUL, so splitting on NUL alone yields one useless blob.
    return " ".join(raw.replace("\0", " ").split())


def proc_comm(pid: int) -> str:
    return read(f"/proc/{pid}/comm").strip()


# --------------------------------------------------------------------------
# classification
# --------------------------------------------------------------------------

VOLATILE = [
    (re.compile(r"--(crashpad-handler-pid|renderer-client-id|launch-time-ticks|"
                r"metrics-shmem-handle|shared-files|field-trial-handle|"
                r"enable-crash-reporter|change-stack-guard-on-fork|"
                r"variations-seed-version|string-annotations)=\S*"), ""),
    (re.compile(r"--config\s+\S+"), "--config <redacted>"),
    (re.compile(r"\b\d{4,}\b"), "<n>"),
    (re.compile(r"/tmp/\S+"), "<tmp>"),
]


def normalise(cmd: str) -> str:
    """Collapse a command to what makes two invocations 'the same thing'.

    Tokens and pids differ between copies of one server; keeping them would
    make every duplicate look unique, which is precisely the blindness this
    script exists to fix. Also drops the config blob so a bearer token never
    reaches the log.
    """
    for pattern, repl in VOLATILE:
        cmd = pattern.sub(repl, cmd)
    return " ".join(cmd.split())[:200]


def family(cmd: str, comm: str) -> str:
    """Group processes the way a human thinks about them."""
    if "/opt/google/chrome" in cmd:
        return "chrome"
    if "claude-desktop" in cmd:
        return "claude-desktop"
    if comm == "claude" or "/claude-code/" in cmd:
        return "claude-cli"
    # MCP servers are the accumulation that matters here: one set per session.
    # Name them by the segment *after* the mcp directory -- `/.local/mcp/discord/`
    # is the container, `discord` is the server, and only the latter is useful
    # when five of them are sitting in a report.
    m = re.search(r"/mcp/([A-Za-z0-9_.-]+)", cmd)
    if m:
        return f"mcp:{m.group(1)}"
    m = re.search(r"/([A-Za-z0-9_.-]+[-_]?[Mm][Cc][Pp])[/-]", cmd)
    if m:
        return f"mcp:{m.group(1).lower().replace('-mcp', '').replace('_mcp', '')}"
    if re.search(r"\bmcp[- ]", cmd):
        return "mcp:other"
    if re.search(r"next-server|turbopack|next dev|vite|nodemon", cmd):
        return "dev-server"
    if comm in ("node", "bun", "deno"):
        return comm
    return comm or "?"


# --------------------------------------------------------------------------
# snapshot
# --------------------------------------------------------------------------

def take_snapshot() -> dict:
    live = pids()
    j0 = {p: proc_jiffies(p) for p in live}
    c_tot0, c_idle0 = cpu_totals()

    time.sleep(SAMPLE_SECS)

    c_tot1, c_idle1 = cpu_totals()
    d_tot = c_tot1 - c_tot0
    d_idle = c_idle1 - c_idle0
    busy_pct = round(100 * (d_tot - d_idle) / d_tot, 1) if d_tot > 0 else 0.0

    procs = []
    for p in pids():
        if p not in j0:
            continue  # started mid-sample; no baseline, so no honest rate
        cmd = proc_cmd(p)
        if not cmd:
            continue  # kernel thread
        cpu_pct = round(100 * (proc_jiffies(p) - j0[p]) / HZ / SAMPLE_SECS, 1)
        procs.append({
            "pid": p,
            "comm": proc_comm(p),
            "cmd": cmd,
            "cpu_pct": max(cpu_pct, 0.0),
            "pss_mb": round(proc_pss_kb(p) / 1024, 1),
        })

    mi = meminfo()
    total_kb = mi.get("MemTotal", 1)
    avail_kb = mi.get("MemAvailable", 0)
    swap_used_mb = round((mi.get("SwapTotal", 0) - mi.get("SwapFree", 0)) / 1024)
    load1, load5, load15 = (read("/proc/loadavg").split() + ["0"] * 3)[:3]

    fams: dict[str, dict] = defaultdict(lambda: {"procs": 0, "pss_mb": 0.0, "cpu_pct": 0.0})
    dupes: dict[str, dict] = defaultdict(lambda: {"count": 0, "pss_mb": 0.0, "cpu_pct": 0.0, "example_pid": 0})

    for pr in procs:
        fam = family(pr["cmd"], pr["comm"])
        pr["family"] = fam
        f = fams[fam]
        f["procs"] += 1
        f["pss_mb"] += pr["pss_mb"]
        f["cpu_pct"] += pr["cpu_pct"]

        key = normalise(pr["cmd"])
        d = dupes[key]
        d["count"] += 1
        d["pss_mb"] += pr["pss_mb"]
        d["cpu_pct"] += pr["cpu_pct"]
        d["example_pid"] = pr["pid"]
        d["family"] = fam

    for f in fams.values():
        f["pss_mb"] = round(f["pss_mb"], 1)
        f["cpu_pct"] = round(f["cpu_pct"], 1)

    dupe_list = [
        {"cmd": k, **{kk: (round(vv, 1) if isinstance(vv, float) else vv)
                      for kk, vv in v.items()}}
        for k, v in dupes.items() if v["count"] > 1
    ]
    dupe_list.sort(key=lambda d: d["pss_mb"], reverse=True)

    used_pct = round(100 * (total_kb - avail_kb) / total_kb, 1)
    total_mb = round(total_kb / 1024)

    alerts = []
    for d in dupe_list:
        if d.get("family") in MULTIPROCESS_BY_DESIGN:
            continue
        if d["count"] >= DUPE_MIN_COUNT and d["pss_mb"] >= DUPE_MIN_MB:
            alerts.append(
                f"{d['count']} copies of the same process holding "
                f"{d['pss_mb']:.0f} MB: {d['cmd'][:90]}"
            )
    if used_pct >= MEM_WARN_PCT:
        alerts.append(f"memory {used_pct}% used ({total_mb - round(avail_kb/1024)} of {total_mb} MB)")
    if swap_used_mb >= SWAP_WARN_MB:
        alerts.append(f"swap in use: {swap_used_mb} MB -- real memory pressure, not just a full cache")
    for name, f in fams.items():
        share = 100 * f["pss_mb"] / total_mb if total_mb else 0
        if share >= FAMILY_WARN_PCT:
            alerts.append(f"{name} alone is {share:.0f}% of RAM ({f['pss_mb']:.0f} MB over {f['procs']} procs)")

    # One hot renderer is a bad tab. Several going hot at the same instant is
    # something injected into all of them -- an extension's content script, most
    # likely -- because unrelated pages have no reason to synchronise. Recording
    # the count is what tells those two apart after the fact, when the processes
    # are gone and Chrome can no longer be asked.
    renderers = [p for p in procs
                 if p["family"] == "chrome" and "--type=renderer" in p["cmd"]]
    hot = [p for p in renderers if p["cpu_pct"] >= 50]
    chrome_state = {
        "renderers": len(renderers),
        "hot_renderers": len(hot),
        "hottest_pct": max((p["cpu_pct"] for p in renderers), default=0.0),
        "extension_renderers": sum(1 for p in renderers if "--extension-process" in p["cmd"]),
    }
    if len(hot) >= 3:
        alerts.append(
            f"{len(hot)} chrome renderers hot at once "
            f"(max {chrome_state['hottest_pct']:.0f}% of a core) -- simultaneous across "
            f"unrelated tabs points at an extension content script, not page content"
        )

    top_cpu = sorted(procs, key=lambda p: p["cpu_pct"], reverse=True)[:5]
    top_mem = sorted(procs, key=lambda p: p["pss_mb"], reverse=True)[:5]
    trim = lambda rows: [{**r, "cmd": r["cmd"][:120]} for r in rows]

    # Only families that amount to something are stored. A snapshot listing
    # every one of ~90 idle daemons at 2 MB was 12 kB a tick, most of it noise
    # that made both the file and the report harder to read.
    kept = {k: v for k, v in fams.items() if v["pss_mb"] >= 10 or v["cpu_pct"] >= 1}

    return {
        "ts": datetime.now().isoformat(timespec="seconds"),
        "cpu": {"busy_pct": busy_pct, "cores": NCPU,
                "load": [float(load1), float(load5), float(load15)]},
        "mem": {"total_mb": total_mb, "used_pct": used_pct,
                "avail_mb": round(avail_kb / 1024), "swap_used_mb": swap_used_mb},
        "procs_sampled": len(procs),
        "chrome": chrome_state,
        "families": dict(sorted(kept.items(), key=lambda kv: kv[1]["pss_mb"], reverse=True)),
        "duplicates": dupe_list[:10],
        "top_cpu": trim(top_cpu),
        "top_mem": trim(top_mem),
        "alerts": alerts,
    }


def append(snap: dict) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    with open(SNAPSHOTS, "a") as fh:
        fh.write(json.dumps(snap) + "\n")
    # Bounded by line count rather than a logrotate config, so the file cannot
    # quietly become the thing eating the disk.
    try:
        lines = SNAPSHOTS.read_text().splitlines()
        if len(lines) > MAX_LINES:
            SNAPSHOTS.write_text("\n".join(lines[-MAX_LINES:]) + "\n")
    except OSError:
        pass


# --------------------------------------------------------------------------
# report
# --------------------------------------------------------------------------

def load_since(hours: float) -> list[dict]:
    if not SNAPSHOTS.exists():
        return []
    cutoff = datetime.now() - timedelta(hours=hours)
    out = []
    for line in SNAPSHOTS.read_text().splitlines():
        try:
            s = json.loads(line)
            if datetime.fromisoformat(s["ts"]) >= cutoff:
                out.append(s)
        except (json.JSONDecodeError, KeyError, ValueError):
            continue
    return out


def report(hours: float) -> int:
    snaps = load_since(hours)
    if not snaps:
        print(f"No snapshots in the last {hours:g}h. Is resource-watchdog.timer enabled?")
        print("  systemctl --user status resource-watchdog.timer")
        return 1

    first, last = snaps[0]["ts"][11:16], snaps[-1]["ts"][11:16]
    print(f"resource report  {first}-{last}  ({len(snaps)} snapshots, every ~5 min)\n")

    busy = [s["cpu"]["busy_pct"] for s in snaps]
    used = [s["mem"]["used_pct"] for s in snaps]
    print(f"  CPU busy   avg {sum(busy)/len(busy):5.1f}%   peak {max(busy):5.1f}%")
    print(f"  Memory     avg {sum(used)/len(used):5.1f}%   peak {max(used):5.1f}%"
          f"   ({snaps[-1]['mem']['total_mb']} MB total)")
    peak_swap = max(s["mem"]["swap_used_mb"] for s in snaps)
    if peak_swap:
        print(f"  Swap       peak {peak_swap} MB")

    # Mean across snapshots, not a sum: a family present in every tick would
    # otherwise look N times larger than one that appeared once.
    fam_mem: dict[str, list[float]] = defaultdict(list)
    fam_cpu: dict[str, list[float]] = defaultdict(list)
    for s in snaps:
        for name, f in s["families"].items():
            fam_mem[name].append(f["pss_mb"])
            fam_cpu[name].append(f["cpu_pct"])

    print("\n  Memory by family (mean PSS, peak):")
    ranked = sorted(fam_mem.items(), key=lambda kv: sum(kv[1]) / len(kv[1]), reverse=True)
    for name, vals in ranked[:8]:
        print(f"    {sum(vals)/len(vals):8.0f} MB  peak {max(vals):7.0f} MB   {name}")

    print("\n  CPU by family (mean % of one core, peak):")
    for name, vals in sorted(fam_cpu.items(), key=lambda kv: max(kv[1]), reverse=True)[:8]:
        if max(vals) < 1:
            continue
        print(f"    {sum(vals)/len(vals):8.1f}%  peak {max(vals):7.1f}%   {name}")

    bursts = [s for s in snaps if s.get("chrome", {}).get("hot_renderers", 0) >= 3]
    if bursts:
        print(f"\n  Chrome multi-renderer bursts: {len(bursts)} of {len(snaps)} snapshots")
        for s in bursts[-3:]:
            c = s["chrome"]
            print(f"    {s['ts'][11:19]}  {c['hot_renderers']} of {c['renderers']} renderers hot, "
                  f"max {c['hottest_pct']:.0f}%")

    worst: dict[str, dict] = {}
    for s in snaps:
        for d in s["duplicates"]:
            if d["count"] < 2:
                continue
            cur = worst.get(d["cmd"])
            if cur is None or d["pss_mb"] > cur["pss_mb"]:
                worst[d["cmd"]] = d
    dupes = sorted(worst.values(), key=lambda d: d["pss_mb"], reverse=True)[:5]
    if dupes:
        print("\n  Duplicate processes (worst seen):")
        for d in dupes:
            print(f"    {d['count']:3d} copies  {d['pss_mb']:7.0f} MB   {d['cmd'][:78]}")

    # Aggregate on the alert with its numbers stripped: "3 copies ... 808 MB"
    # and "3 copies ... 789 MB" are one recurring condition, and counting them
    # separately is how a persistent problem disguises itself as noise.
    alerts: dict[str, int] = defaultdict(int)
    example: dict[str, str] = {}
    for s in snaps:
        for a in s["alerts"]:
            key = re.sub(r"[\d.]+", "#", a)
            alerts[key] += 1
            example.setdefault(key, a)
    if alerts:
        print("\n  Alerts (times seen):")
        for key, n in sorted(alerts.items(), key=lambda kv: kv[1], reverse=True)[:8]:
            print(f"    {n:3d}x  {example[key][:100]}")
    else:
        print("\n  No alerts in this window.")
    return 0


def main() -> int:
    args = sys.argv[1:]
    if args and args[0] == "--report":
        hours = float(args[1]) if len(args) > 1 else 6.0
        return report(hours)
    if args and args[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    snap = take_snapshot()
    append(snap)
    if sys.stdout.isatty():
        print(json.dumps(snap, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
