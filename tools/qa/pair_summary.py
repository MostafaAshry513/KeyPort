#!/usr/bin/env python3
"""Pair summary for a preview run that measured two APKs in one job.

Usage: pair_summary.py <after-dir> <before-dir> [load-dir]

Reads each side's logcat-full.txt for the KPPreview lines and prints, for each side, the wall-clock
time from t=open to the paint lines it has (t=headpost, t=fullpost), then the ratio between the sides.
Also prints the runner load captured around each side, because a pair measured under different load on
the two sides says nothing: on this project two runs of the same APK differed by 2.4x when one shared
the runner pool and the other did not.

Three things this must never do, because all three put a false statement in the record:
  * report "no KPPreview lines" for a build that printed them but whose timestamps this parser could
    not read. That is a parser defect, and it reads as a fact about the build. The two states are
    printed differently and neither invents a number.
  * leave a ratio silently absent. A paint line one side does not print is reported with the side that
    lacks it, because a missing ratio line reads as "no ratio was needed" rather than "not computable".
  * guess a timestamp format. preview_rows.sh captures with `adb logcat -v threadtime`, so a line looks
    like "12-05 22:15:09.457  1458  3547 I KPPreview: t=open bytes:330017"; other harness scripts use
    `-v epoch`, whose lines start with the epoch seconds. Both are parsed, threadtime first. Deltas are
    computed inside one run, so threadtime needs no year.
"""
import os, re, sys

PAINTS = ("t=headpost", "t=fullpost")

# 12-05 22:15:09.457  1458  3547 I KPPreview: ...
THREADTIME = re.compile(r"^(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d+)")
# 1796515650.962  1458  3547 I KPPreview: ...
EPOCH = re.compile(r"^\s*(\d{10,}\.\d+)")


def read_lines(d):
    f = os.path.join(d, "logcat-full.txt")
    if not os.path.exists(f):
        return None
    return [l.rstrip("\n") for l in open(f, errors="replace") if "KPPreview" in l]


def ts_of(line):
    """Seconds from either logcat format, or None. Threadtime is seconds-within-the-day."""
    m = THREADTIME.match(line)
    if m:
        _, day, hh, mi, ss, frac = m.groups()
        return int(day) * 86400 + int(hh) * 3600 + int(mi) * 60 + int(ss) + float("0." + frac)
    m = EPOCH.match(line)
    if m:
        return float(m.group(1))
    return None


def stamps(lines):
    """[(seconds, line)] in file order, made monotonic across a midnight rollover inside one run."""
    out, unparsed, last = [], [], None
    for l in lines:
        t = ts_of(l)
        if t is None:
            unparsed.append(l)
            continue
        if last is not None:
            while t < last:  # crossed midnight; the day field rolled over
                t += 86400
        last = t
        out.append((t, l))
    return out, unparsed


def side(d):
    lines = read_lines(d)
    if lines is None:
        return {"dir": d, "state": "no file"}
    if not lines:
        return {"dir": d, "state": "no lines"}
    st, unparsed = stamps(lines)
    if not st:
        return {"dir": d, "state": "unparsed", "n": len(lines), "first": lines[0][:160]}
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
    return {"dir": d, "state": "ok" if opens else "no open", "opens": len(opens), "ms": ms,
            "parse": parse, "items": items, "bytes": nbytes, "tail": tail, "kind": kind,
            "unparsed": len(unparsed)}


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


def say(s, label):
    if s["state"] == "no file":
        print("  %-6s %s: no logcat-full.txt in this side" % (label, s["dir"]))
    elif s["state"] == "no lines":
        print("  %-6s %s: no KPPreview lines in this side's logcat (this build does not print them)" % (label, s["dir"]))
    elif s["state"] == "unparsed":
        print("  %-6s %s: KPPreview lines PRESENT (%d) but no timestamp could be parsed - the parser needs fixing,"
              " not the build; first line: %s" % (label, s["dir"], s["n"], s["first"]))
    elif s["state"] == "no open":
        print("  %-6s %s: KPPreview lines parsed but no t=open line, so there is nothing to measure from" % (label, s["dir"]))
    else:
        parts = ["open->%s %d ms" % (k.replace("t=", ""), v) for k, v in sorted(s["ms"].items())]
        tail = ("; tail %d ms %d items" % s["tail"]) if s["tail"] else ""
        extra = ("; %d lines had no parseable timestamp" % s["unparsed"]) if s["unparsed"] else ""
        if s["parse"] is None:
            work = "; no parse line"
        else:
            work = "; %s parse %d ms (%s items); %s bytes" % (s["kind"] or "one pass", s["parse"], s["items"], s["bytes"])
        print("  %-6s %s: %s%s%s%s" % (label, s["dir"], ", ".join(parts) or "no paint line", work, tail, extra))


def main():
    after_dir = sys.argv[1] if len(sys.argv) > 1 else "preview-after"
    before_dir = sys.argv[2] if len(sys.argv) > 2 else "preview-before"
    load_dir = sys.argv[3] if len(sys.argv) > 3 else None
    a, b = side(after_dir), side(before_dir)
    print("Pair, both sides measured in this job:")
    print("  after  %s: %s" % (after_dir, prov(after_dir)))
    print("  before %s: %s" % (before_dir, prov(before_dir)))
    say(b, "before")
    say(a, "after")
    if a.get("state") == "ok" and b.get("state") == "ok":
        for key in PAINTS:
            av, bv = a["ms"].get(key), b["ms"].get(key)
            name = key.replace("t=", "")
            if av is None or bv is None:
                # A paint one side does not print is not a ratio of zero. Name the side that lacks it, so an
                # absent ratio line can never read as "no ratio was needed". The pair kp-head-trace against
                # kp-trace-main lands here for headpost by design: the one-pass tree has no head to post.
                miss = [s for s, v in (("before", bv), ("after", av)) if v is None]
                print("  ratio %s: not computed, the %s side%s %s no %s line" % (
                    name, " and ".join(miss), "" if len(miss) == 1 else "s", "has" if len(miss) == 1 else "have", key))
            elif av == 0:
                print("  ratio %s before/after: not computable, the after side measured 0 ms" % name)
            else:
                print("  ratio %s before/after: %.2fx (%d ms -> %d ms)" % (name, bv / av, bv, av))
    else:
        print("  ratio: not computed, one or both sides gave no numbers (see the lines above)")
    lo = load(load_dir)
    if lo:
        print("  runner load: nproc=%s start=%s between=%s end=%s" % (
            lo.get("nproc", "?"), lo.get("start", "?"), lo.get("between", "?"), lo.get("end", "?")))


if __name__ == "__main__":
    main()
