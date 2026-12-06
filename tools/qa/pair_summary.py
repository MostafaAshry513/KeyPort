#!/usr/bin/env python3
"""Pair summary for a preview run that measured two APKs in one job.

Usage: pair_summary.py <after-dir> <before-dir> [load-dir]

Reads each side's logcat-full.txt for the KPPreview epoch lines and prints, for each side, the
absolute wall-clock times from t=open to the paint lines it has (t=headpost, t=fullpost), then the
ratio between the sides. Also prints the runner load captured around each side, because a pair
measured under different load on the two sides says nothing: on this project two runs of the same
APK differed by 2.4x when one shared the runner pool and the other did not.

Never fails on missing lines. A build without instrumentation prints none, and the row that reads
this says so instead of inventing a number.
"""
import os, re, sys, glob

PAINTS = ("t=headpost", "t=fullpost")


def read_lines(d):
    f = os.path.join(d, "logcat-full.txt")
    if not os.path.exists(f):
        return []
    return [l.rstrip("\n") for l in open(f, errors="replace") if "KPPreview" in l]


def stamps(lines):
    """epoch seconds for each KPPreview line, in file order."""
    out = []
    for l in lines:
        m = re.match(r"\s*(\d{10,}\.\d+)", l)
        if m:
            out.append((float(m.group(1)), l))
    return out


def side(d):
    lines = read_lines(d)
    st = stamps(lines)
    if not st:
        return {"dir": d, "opens": 0, "ms": {}, "parse": None, "items": None, "bytes": None}
    # the last complete open sequence in the file: the run opens the pane several times
    opens = [i for i, (_, l) in enumerate(st) if "t=open" in l]
    ms, parse, items, nbytes, tail, kind = {}, None, None, None, None, None
    if opens:
        o = opens[-1]
        t0 = st[o][0]
        for t, l in st[o:]:
            for p in PAINTS:
                if p in l and p not in ms:
                    ms[p] = round((t - t0) * 1000)
            if "t=parse:" in l and parse is None:
                m = re.search(r"t=parse:(\d+) queued:(\d+) items:(\d+) bytes:(\d+)", l)
                if m:
                    parse = int(m.group(1)); items = int(m.group(3)); nbytes = int(m.group(4)); kind = "one pass"
            if "t=head:" in l and parse is None:
                m = re.search(r"t=head:(\d+) queued:(\d+) blocks:(\d+) bytes:(\d+)", l)
                if m:
                    parse = int(m.group(1)); items = int(m.group(3)); nbytes = int(m.group(4)); kind = "head"
            if "t=tail:" in l and tail is None:
                m = re.search(r"t=tail:(\d+) items:(\d+)", l)
                if m:
                    tail = (int(m.group(1)), int(m.group(2)))
    return {"dir": d, "opens": len(opens), "ms": ms, "parse": parse, "items": items,
            "bytes": nbytes, "tail": tail, "kind": kind}


def prov(d):
    """Build id and APK line as the side's own results.md recorded them, not as the dispatch inputs said."""
    f = os.path.join(d, "results.md")
    if not os.path.exists(f):
        return "no results.md"
    build = apk = None
    for l in open(f, errors="replace"):
        l = l.strip()
        if l.startswith("Tested build:") and build is None:
            build = l
        if l.startswith("Tested APK") and apk is None:
            apk = l
    return "; ".join(x for x in (build, apk) if x) or "results.md carries no identity lines"


def load(d):
    if not d:
        return {}
    out = {}
    for name, key in (("kp-la-0", "start"), ("kp-la-1", "between"), ("kp-la-2", "end")):
        p = os.path.join(d, name)
        if os.path.exists(p):
            out[key] = open(p).read().strip()
    p = os.path.join(d, "kp-nproc")
    if os.path.exists(p):
        out["nproc"] = open(p).read().strip()
    return out


def main():
    after_dir = sys.argv[1] if len(sys.argv) > 1 else "preview-after"
    before_dir = sys.argv[2] if len(sys.argv) > 2 else "preview-before"
    load_dir = sys.argv[3] if len(sys.argv) > 3 else None
    a, b = side(after_dir), side(before_dir)
    print("Pair, both sides measured in this job:")
    print("  after  %s: %s" % (after_dir, prov(after_dir)))
    print("  before %s: %s" % (before_dir, prov(before_dir)))
    for label, s in (("before", b), ("after", a)):
        if not s["opens"]:
            print("  %-6s %s: no KPPreview lines (not an instrumented build)" % (label, s["dir"]))
            continue
        parts = ["open->%s %d ms" % (k.replace("t=", ""), v) for k, v in sorted(s["ms"].items())]
        tail = ("; tail %d ms %d items" % s["tail"]) if s["tail"] else ""
        print("  %-6s %s: %s; %s parse %s ms (%s items); %s bytes%s" % (
            label, s["dir"], ", ".join(parts) or "no paint line",
            s["kind"] or "parse", s["parse"] if s["parse"] is not None else "?",
            s["items"] if s["items"] is not None else "?",
            s["bytes"] if s["bytes"] is not None else "?", tail))
    for key in ("t=headpost", "t=fullpost"):
        av, bv = a["ms"].get(key), b["ms"].get(key)
        if av and bv:
            print("  ratio %s before/after: %.2fx (%d ms -> %d ms)" % (key.replace("t=", ""), bv / av, bv, av))
    lo = load(load_dir)
    if lo:
        print("  runner load: nproc=%s start=%s between=%s end=%s" % (
            lo.get("nproc", "?"), lo.get("start", "?"), lo.get("between", "?"), lo.get("end", "?")))


if __name__ == "__main__":
    main()
