#!/usr/bin/env python3
"""Layout oracle on a uiautomator dump. Usage: layout_check.py dump.xml. Prints one finding per line (empty = clean).
Findings: OFFSCREEN (text node outside the screen), OVERLAP (two text nodes cover each other), NOSTATUS (no 'Ln x, Col y' while an editor should be visible is reported by the caller, not here)."""
import re, sys
x = open(sys.argv[1], errors="ignore").read()
nodes = []
# quote-aware, as lib/text_attrs.inc.sh matches: a '>' inside an attribute value is ordinary text on a terminal screen,
# and the plain pattern stops there - the node then loses its bounds and this check silently skips it.
for m in re.finditer(r'''<node(?:[^>"']|"[^"]*"|'[^']*')*>''', x):
    n = m.group(0)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    t = re.search(r' text="([^"]*)"', n); d = re.search(r'content-desc="([^"]*)"', n)
    c = re.search(r' class="([^"]*)"', n); ck = 'clickable="true"' in n
    pk = re.search(r' package="([^"]*)"', n)
    if pk and pk.group(1) != "app.keyport.ide": continue   # system UI / system pickers are not ours
    a = list(map(int, b.groups()))
    nodes.append(dict(b=a, t=(t.group(1) if t else ""), d=(d.group(1) if d else ""), c=(c.group(1) if c else ""), ck=ck))
if not nodes: print("EMPTYDUMP"); sys.exit(0)
W = max(n["b"][2] for n in nodes); H = max(n["b"][3] for n in nodes)
out = []
leaf = [n for n in nodes if (n["t"].strip() or n["d"].strip()) and "CodeEditor" not in n["c"] and "KpEditor" not in n["c"]
        and (n["b"][2]-n["b"][0])*(n["b"][3]-n["b"][1]) > 0 and (n["b"][2]-n["b"][0])*(n["b"][3]-n["b"][1]) < 0.35*W*H]
for n in leaf:
    l, t, r, b = n["b"]
    if n["t"].strip() and (l < -2 or r > W + 2 or t < -2 or b > H + 2):
        out.append("OFFSCREEN %r bounds=%s screen=%dx%d" % (n["t"][:40], n["b"], W, H))
seen = set()
NOOV = "--no-overlap" in sys.argv   # an open overlay (palette, quick open, find...) floats over the bars by design
for i in range(0 if not NOOV else len(leaf), len(leaf)):
    for j in range(i+1, len(leaf)):
        p, q = leaf[i], leaf[j]
        if not (p["t"].strip() and q["t"].strip()): continue
        if "\u2588" in p["t"] or "\u2588" in q["t"]: continue   # the palette / quick-open input floats over the bars by design
        l = max(p["b"][0], q["b"][0]); t = max(p["b"][1], q["b"][1]); r = min(p["b"][2], q["b"][2]); b = min(p["b"][3], q["b"][3])
        if r <= l or b <= t: continue
        ia = (r-l)*(b-t)
        sa = min((p["b"][2]-p["b"][0])*(p["b"][3]-p["b"][1]), (q["b"][2]-q["b"][0])*(q["b"][3]-q["b"][1]))
        if sa and ia / sa > 0.45 and (p["t"], q["t"]) not in seen:
            seen.add((p["t"], q["t"]))
            out.append("OVERLAP %r %s with %r %s (%d%% of the smaller)" % (p["t"][:30], p["b"], q["t"][:30], q["b"], 100*ia//sa))
print("\n".join(out))
