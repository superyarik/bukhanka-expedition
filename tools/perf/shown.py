#!/usr/bin/env python3
"""Intervals between the frames a phone has SHOWN, per measured window. Used by phone.sh.

shown.py <logcat -v monotonic> <SurfaceFlinger --latency dumps> <main csv> <out csv>
"""
import math
import re
import sys

PENDING = 2 ** 63 - 1


def windows(lines):
    """[(scene, run, begin_ns, end_ns)] from the GFX_WINDOW marks; the log clock is the frame clock."""
    begun, found = {}, []
    for line in lines:
        mark = re.match(r"\s*(\d+\.\d+)\s.*GFX_WINDOW,([^,]+),(\d+),(begin|end)", line)
        if not mark:
            continue
        at, key = int(float(mark[1]) * 1e9), (mark[2], mark[3])
        if mark[4] == "begin":
            begun[key] = at
        elif key in begun:
            found.append((*key, begun.pop(key), at))
    return found


def presents(lines):
    """Refresh period, the present times of all dumps and the times before which frames were lost."""
    refresh, times, holes, newest = 0, set(), [], 0
    dump = []

    def close():
        nonlocal newest
        if not dump:
            return
        if newest and min(dump) > newest:
            holes.append(min(dump))
        times.update(dump)
        newest = max(newest, max(dump))
        dump.clear()

    for line in lines:
        parts = line.split()
        if parts == ["DUMP"]:
            close()
        elif len(parts) == 1 and parts[0].isdigit():
            refresh = int(parts[0])
        elif len(parts) == 3 and parts[1].isdigit() and 0 < int(parts[1]) < PENDING:
            dump.append(int(parts[1]))  # the second column is the present time
    close()
    return refresh, sorted(times), holes


def rank(values, share):
    return values[max(math.ceil(share * len(values)) - 1, 0)]


def rows(marks, frames):
    refresh, times, holes = presents(frames)
    for scene, run, begin, end in windows(marks):
        inside = [t for t in times if begin <= t <= end]
        lost = [h for h in holes if begin < h <= end]
        gaps = sorted((b - a) / 1e6 for a, b in zip(inside, inside[1:]) if not any(a < h <= b for h in lost))
        if not gaps or not refresh:
            yield scene, run, 0, "", "", "", "0.00", len(lost)
            continue
        p50 = rank(gaps, 0.5)
        # Half a period of slack: the present times jitter around the multiples of the period.
        long = sum(g > p50 + 1.5 * refresh / 1e6 for g in gaps) * 100.0 / len(gaps)
        yield (scene, run, len(gaps), "%.2f" % p50, "%.2f" % rank(gaps, 0.95), "%.1f" % long,
               "%.2f" % (sum(gaps) * 1e6 / (end - begin)), len(lost))


def main():
    marks, frames, main_csv, out = sys.argv[1:5]
    with open(main_csv, encoding="utf-8") as file:
        first = file.read().splitlines()[1:2]
    sha, device = (first[0].split(",")[1:3]) if first else ("", "")
    with open(marks, encoding="utf-8", errors="replace") as m, open(frames, encoding="utf-8", errors="replace") as f:
        found = list(rows(m, f))
    if not any(row[2] for row in found):
        sys.exit("shown.py: no frames inside a measured window")
    with open(out, "w", encoding="utf-8") as file:
        file.write("sha,device,scene,run,intervals,shown_p50_ms,shown_p95_ms,long_pct,covered,holes\n")
        for row in found:
            file.write(",".join(map(str, (sha, device, *row))) + "\n")


if __name__ == "__main__":
    main()
