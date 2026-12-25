#!/usr/bin/env python3
"""BDFIT analysis: does the big read-only viewer's last row clear its footer? Usage: viewer_fit.py <ui-dump.xml> [label]
Reads real row nodes only (text 'N  line of text ...', one line, row-sized), the header container (text holds
'read-only viewer') and the footer container (text starts 'Up/Down PgUp/PgDn' or 'Go to line' or 'Find:').
Prints header bottom, footer top, L, pitch P, n, the row Text heights and the verdict. Exit 0 pass, 2 fail, 1 no signal.
UNPROVEN until it has run on a real viewer dump: the selectors come from BigViewer.kt, not from a dump."""
import re, sys, html, os
x = open(sys.argv[1], errors='ignore').read(); label = sys.argv[2] if len(sys.argv) > 2 else ''
nodes = []
# quote-aware, as lib/text_attrs.inc.sh matches: a '>' inside an attribute value is ordinary viewer text, and the plain
# pattern stops there and loses the node's label.
for m in re.finditer(r'''<node(?:[^>"']|"[^"]*"|'[^']*')*>''', x):
    n = m.group(0); t = re.search(r' text="([^"]*)"', n); b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if b: nodes.append((html.unescape(t.group(1)) if t else '',) + tuple(map(int, b.groups())))
W = max([n[3] for n in nodes] or [0])
rows = sorted([n for n in nodes if re.match(r'\s*\d+  \S', n[0]) and '\n' not in n[0] and 0 < n[4]-n[2] <= 150], key=lambda n: n[2])
hdr = [n for n in nodes if 'read-only viewer' in n[0]]
# The real footer, not any text that looks like it: the hint line starts 'Up/Down PgUp/PgDn', and the two prompts end in
# the block cursor ('Go to line: 5000\u2588', 'Find: x\u2588'). A bare 'Go to line' is also a palette entry on other screens, so
# the footer must also sit at or below the last row, and the lowest candidate wins.
ftr0 = [n for n in nodes if re.match(r'(Up/Down PgUp/PgDn|(Go to line|Find): .*\u2588)', n[0])]
ftr = sorted([n for n in ftr0 if rows and n[2] >= rows[-1][2]], key=lambda n: -n[2])
if len(rows) < 4 or not hdr or not ftr:
    print('%s NO-SIGNAL: rows %d, header %s, footer %s' % (label, len(rows), bool(hdr), bool(ftr))); sys.exit(1)
f = ftr[0]
# The footer Text sits inside padding(8.dp) in the background box that starts where the list ends; uiautomator reports
# the Text. A real container is strictly larger than the Text (the Text itself must not count as its own container).
PAD = 8.0*float(os.environ.get('KP_DENSITY', '280'))/160.0
cont = [n for n in nodes if n[2] <= f[2] and n[4] >= f[4] and (n[4]-n[2]) <= 220 and (n[3]-n[1]) >= 0.8*W and (n[2] < f[2] or n[4] > f[4])]
ft = min([n[2] for n in cont] or [f[2]-PAD])
P = (rows[-1][2]-rows[0][2])/(len(rows)-1); L = ft-rows[0][2]
hs = sorted(n[4]-n[2] for n in rows); med = hs[len(hs)//2]; tol = max(2.0, 0.03*P)
short = [(i+1, n[4]-n[2]) for i, n in enumerate(rows) if (n[4]-n[2]) < med-tol]
# the row Text has an explicit height; the row box is the pitch. The text node can be shorter than the box (3 px
# blind spot), so the box bottom is first row top + n x pitch.
box_bottom = rows[0][2] + len(rows)*P
under = rows[-1][4] > ft + 1 or box_bottom > ft + 1
waste = ft - box_bottom
# text taller than its box is clipped text, a different and worse symptom than waste. uiautomator usually reports
# bounds already clipped to the parent, so this can stay silent for clipped text; judge the frame for that case.
tall = [(i+1, n[4]-n[2]) for i, n in enumerate(rows) if (n[4]-n[2]) > P+tol]
ok = not short and not tall and not under and 0 <= waste < P
print('%s rows %d, pitch %.1f, text height %d, first row top %d, footer box top %d, L %d, box bottom %d, waste %.1f, short %s, text taller than box %s -> %s'
      % (label, len(rows), P, med, rows[0][2], ft, L, box_bottom, waste, short or 'none', tall or 'none', 'PASS' if ok else 'FAIL'))
sys.exit(0 if ok else 2)
