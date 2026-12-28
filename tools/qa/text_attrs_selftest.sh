#!/usr/bin/env bash
# text_attrs_selftest.sh - the enclosing-node reader, tested before it is used by a row.
#
# WHY A CASE AND NOT A CONVERSION. landscape_rows.sh's palette-band row needs "the smallest node that encloses the node
# whose text says Close palette" - the panel's header, whose top and right edges are the panel's own. The helper it used
# parsed nodes with `<node [^>]*>`, which stops at the first '>' inside content-desc, so a palette header whose description
# carries a shell redirect reads as a node with no bounds. The library already carries the quote-aware pattern; this adds
# the one function the row needs and pins its three answers with cases first.
#
# THE THREE ANSWERS, AND THE THIRD IS THE ONE THIS SUITE HAS BEEN BITTEN BY. One match: the smallest node that encloses it.
# Two nodes carrying the same text: NOTHING, because a reader that picks one of them is a reader that reports a box it
# cannot justify - "text=Search matching two nodes" is in this suite's history for exactly that reason. No match, or a
# match nothing encloses: NOTHING. Every empty answer is a NO-SIGNAL the caller names, never a box of zeroes it treats as
# a reading.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
. tools/qa/lib/text_attrs.inc.sh

# THE ROW WRITER IS NOT UNDER TEST HERE, AND THE STUB SAYS SO. text_attrs.inc.sh writes a row through res/resn, which
# belong to the driver; this file reads a dump and never writes one, so it defined neither and helper_defs_check read
# two calls with nothing in the file behind them. The stub refuses rather than returning zero: a case that ever does
# reach the writer path gets "this file does not exercise the writer" instead of a row written by a function that
# does nothing.
res()  { echo "text_attrs_selftest: reached the row writer (res), which this file does not exercise" >&2; return 2; }
resn() { echo "text_attrs_selftest: reached the row writer (resn), which this file does not exercise" >&2; return 2; }

fails=0
case_() { # name expected actual
  if [ "$2" = "$3" ]; then printf '  PASS  %s\n' "$1"
  else printf '  FAIL  %s   expected %s, got %s\n' "$1" "$2" "$3"; fails=$((fails + 1)); fi
}

# NOWHERE TO WRITE IS NOT THREE WRONG CASES. In a real prepush the temp dir was gone, mktemp failed, `d` was empty, and
# every fixture below became an absolute path at the filesystem root - /one.xml, /two.xml, /redirect.xml - which the
# sandbox refused, so the reader read nothing and this script reported "3 case(s) wrong" with exit 1. A verdict on the
# subject produced by a failure of the apparatus, in the same family as the zero-from-a-failed-read all day.
#
# exit 2 is "not measured" and exit 1 is "measured and wrong". This now says the first when the first is true.
if [ "${MKTEMP_SABOTAGE:-0}" = 1 ]; then
  d=""
else
  d=$(mktemp -d 2>/dev/null) || d=""
fi
if [ -z "$d" ] || [ ! -d "$d" ]; then
  echo "text_attrs_selftest: no temporary directory could be created (mktemp -d failed or returned nothing), so this run had nowhere to write its fixtures and measured nothing - the environment was not ready; the cases were not judged" >&2
  exit 2
fi
trap 'rm -rf "$d"' EXIT
# PAYLOAD kind=synthetic assumption="a uiautomator dump where a Button labelled Close palette sits inside a LinearLayout that is the palette's header; the box the reader must answer is the header's, not the button's"
cat > "$d/one.xml" <<'XML'
<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node class="android.widget.FrameLayout" text="" content-desc="" bounds="[0,0][1000,600]">
    <node class="android.widget.LinearLayout" text="" content-desc="" bounds="[100,100][400,300]">
      <node class="android.widget.Button" text="Close palette" content-desc="" bounds="[120,120][200,180]" />
    </node>
  </node>
</hierarchy>
XML
# PAYLOAD kind=synthetic assumption="two Buttons carrying the same label Search, which is the shape that made a reader report one box for two nodes; the answer here is nothing, and the row names it NO-SIGNAL"
cat > "$d/two.xml" <<'XML'
<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node class="android.widget.FrameLayout" text="" content-desc="" bounds="[0,0][1000,600]">
    <node class="android.widget.Button" text="Search" content-desc="" bounds="[10,10][60,60]" />
    <node class="android.widget.Button" text="Search" content-desc="" bounds="[70,70][120,120]" />
  </node>
</hierarchy>
XML
# PAYLOAD kind=synthetic assumption="a palette header whose content-desc holds a shell redirect (keyport$ ls -l > out), the exact bytes that stop a `<node [^>]*>` parse inside the attribute; the palette band measured at 1604x720 is x 242..1362, y 42..232"
cat > "$d/redirect.xml" <<'XML'
<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node class="android.widget.FrameLayout" text="" content-desc="" bounds="[0,0][1604,720]">
    <node class="android.view.ViewGroup" text="" content-desc="keyport$ ls -l > out" bounds="[242,42][1362,232]">
      <node class="android.widget.TextView" text="" content-desc="&gt; " bounds="[250,66][300,114]" />
      <node class="android.widget.Button" text="Close palette" content-desc="" bounds="[1300,50][1360,110]" />
    </node>
  </node>
</hierarchy>
XML

# AN EMPTY EXPECTATION PASSES WHEN THE READER DOES NOT EXIST, so the first case is that it exists: without it, three of
# the five cases below would be green on a tree with no function at all, which is the absent-input-read-as-a-pass shape.
case_ 'the reader exists' 'function' "$(type -t text_attrs_enclosing || true)"
# SABOTAGE=1 feeds the two-node dump to the single-match expectation, so the reader that answers the ambiguous case by
# picking one of the two is caught here rather than in a row that would print the box it picked.
ONE="$d/one.xml"
if [ "${SABOTAGE:-0}" = 1 ]; then ONE="$d/two.xml"; fi
case_ 'one match: the smallest node that encloses it' '100 100 400 300' "$(text_attrs_enclosing "$ONE" 'Close palette')"
case_ 'the match itself is never returned as its own enclosing node' '100 100 400 300' "$(text_attrs_enclosing "$d/one.xml" '^Close palette$')"
case_ 'two nodes carrying the same text: nothing, because picking one is a box nobody can justify' '' \
      "$(text_attrs_enclosing "$d/two.xml" '^Search$')"
case_ 'no match: nothing' '' "$(text_attrs_enclosing "$d/one.xml" 'No such label')"
case_ 'a description holding a redirect does not stop the parse at the first >' '242 42 1362 232' \
      "$(text_attrs_enclosing "$d/redirect.xml" '^Close palette$')"

printf 'text_attrs_selftest: %d case(s) wrong\n' "$fails"
[ "$fails" -eq 0 ]
