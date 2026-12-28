# tree_rows.inc.sh - the tree's rows as the dump shows them, and the decision that a file arriving after the project opened is
# visible. Shared by folder_open_rows.sh (the device row) and f03_tree_refresh_selftest.sh (the same decision measured on
# fixtures), so the row and its measurement cannot drift apart.
tree_order() { # dump-name -> the fixture's tree rows in screen order, one per line; nothing when the tree is not shown
  python3 - "$OUT/$1.xml" "$FOLDER" a.py b.py sub c.py late.py <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
folder, names = sys.argv[2], set(sys.argv[3:])
nodes = []
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n); b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not (t and b):
        continue
    nodes.append((html.unescape(t.group(1)).strip(),) + tuple(int(v) for v in b.groups()))
# A ROW IS BELOW THE HEADER, AND THAT IS THE ONLY THING THAT MAKES IT A ROW. The first cut asked whether the node sat
# inside the sidebar's own column, taking the header's right edge as the column - and on a phone-width screen the sidebar
# FLOATS OVER the editor (MainActivity.closeOverlaySidebar says so in its own comment), so the tab strip is laid out at
# x=0 underneath it and every open tab passed the column test. Run 50778676536's own EXPAND cell showed it: the order read
# 'a.py b.py sub a.py b.py', which is two tabs and then three tree rows, and a tree cannot hold a.py twice. The header is
# the top of the sidebar, so a tree row starts at or below its bottom edge and a tab, which is level with it, does not.
header = None
for t, x1, y1, x2, y2 in nodes:
    if t == folder or t == folder + '  \u25c0':
        header = (y1, y2)
if header is None:
    raise SystemExit(0)
rows = [(y1, t) for t, x1, y1, x2, y2 in nodes if y1 >= header[1] and t in names]
for y, t in sorted(rows):
    print(t)
PYX
}

# A ROW THAT PROVES A FILE ARRIVING AFTER THE PROJECT OPENED IS VISIBLE (main's code-only backlog, item 7). The product fix
# re-lists the root when the tree is asked for; this is the decision that says whether the screen shows the new file. It is a
# function of two dumps, so it can be measured on fixtures as well as on a device.
tree_has() { # dump-name name -> 1 when the tree lists that name as a row, 0 when it does not
  local order
  order=$(tree_order "$1")
  printf '%s\n' "$order" | grep -qx -- "$2" && echo 1 || echo 0
}
tree_refresh_ok() { # before-dump after-dump name -> 1 when the name was absent before and is a row after
  local b a
  b=$(tree_has "$1" "$3"); a=$(tree_has "$2" "$3")
  [ "$b" = 0 ] && [ "$a" = 1 ] && echo 1 || echo 0
}
