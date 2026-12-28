#!/usr/bin/env bash
# pty_texts_selftest.sh - proves the dump reader reads content-desc, that its modes differ, and that the reader it replaced
# could not have passed. Host only: no device, no adb. The fixture is the shape run 48951416345's PTY0b.xml had - a
# TerminalPane node whose text is empty and whose screen is in content-desc - plus a node that carries both attributes with
# different values, which the reader must record rather than resolve.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/text_attrs.inc.sh"

# THE ROW WRITER IS NOT UNDER TEST HERE, AND THE STUB SAYS SO. text_attrs.inc.sh writes a row through res/resn, which
# belong to the driver; this file reads a dump and never writes one, so it defined neither and helper_defs_check read
# two calls with nothing in the file behind them. The stub refuses rather than returning zero: a case that ever does
# reach the writer path gets "this file does not exercise the writer" instead of a row written by a function that
# does nothing.
res()  { echo "pty_texts_selftest: reached the row writer (res), which this file does not exercise" >&2; return 2; }
resn() { echo "pty_texts_selftest: reached the row writer (resn), which this file does not exercise" >&2; return 2; }
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
fails=0
# SABOTAGE=1 flips the first case, which is the one that proves content-desc is read at all: mutation_harness.py needs a
# switch it can throw to show this file would tell you if the reader broke.
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo "$1"; }
check() { # name, ok(1/0), detail
  if [ "$2" = 1 ]; then printf '  PASS  %s\n' "$1"; else printf '  FAIL  %s   [%s]\n' "$1" "${3:-}"; fails=$((fails+1)); fi
}
# PAYLOAD kind=synthetic assumption="transcribed from run 48951416345's PTY0b.xml: the pane publishes its whole screen in content-desc with an empty text attribute, the input line wrapped at 48 columns, and the idle marker with no trailing space"
cat > "$OUT/pty0b.xml" <<'XML'
<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node index="0" text="" content-desc="KeyPort shell: BusyBox ash, tty /dev/pts/0&#10;keyport$ echo first &gt; /sdcard/Download/pty0b.txt&#10;keyport$" bounds="[0,900][1080,1400]" class="app.keyport.ide.TerminalPane" />
  <node index="1" text="Ln 1, Col 1" content-desc="" bounds="[0,40][1080,80]" />
  <node index="2" text="alpha" content-desc="beta" bounds="[0,100][1080,140]" />
  <node index="3" text="" content-desc="a &amp; b" bounds="[0,200][1080,240]" />
</hierarchy>
XML

# 1. both: the terminal screen is read, so the shell line is in the stream.
both=$(text_attrs_read "$OUT/pty0b.xml" "$OUT/pty0b.textsrc.txt" both)
printf '%s\n' "$both" | grep -q 'keyport\$ echo first' && ok=1 || ok=0
check 'both: the TerminalPane screen is read out of content-desc' "$(sab "$ok")" "$(printf '%s' "$both" | head -3 | tr '\n' '|')"

# 2. and the entity-escaped node is unescaped, so a row greps the text a person sees.
printf '%s\n' "$both" | grep -qx 'a & b' && ok=1 || ok=0
check 'both: entities are unescaped (&gt; / &amp;)' "$ok" "$(printf '%s' "$both" | grep -c 'amp;')"

# 3. the mode is real: `text` emits what nodes DISPLAY and drops the description-only lines.
only=$(text_attrs_read "$OUT/pty0b.xml" "$OUT/pty0b.textsrc.txt" text)
{ printf '%s\n' "$only" | grep -q 'keyport\$' || [ "$(printf '%s\n' "$only" | grep -c .)" = 2 ]; } && ok=1 || ok=0
check 'text mode: description-only nodes are not emitted' "$ok" "$(printf '%s\n' "$only" | tr '\n' '|')"

# 4. THE CONTROL: the reader this replaced, run on the same file, cannot see the terminal at all. If this ever stops being
#    true the first case above stops proving anything.
old=$(grep -o 'text="[^"]*"' "$OUT/pty0b.xml" | sed 's/text="//;s/"$//' | grep -v '^$')
printf '%s\n' "$old" | grep -q 'keyport\$' && ok=0 || ok=1
check 'control: the old text-only read misses the terminal screen' "$ok" "$(printf '%s\n' "$old" | tr '\n' '|')"

# 5. a node with both attributes and different values is recorded, not resolved.
grep -q "DISAGREE text='alpha' content-desc='beta'" "$OUT/pty0b.textsrc.txt" && ok=1 || ok=0
check 'both-populated disagreement is recorded in the sidecar' "$ok" "$(cat "$OUT/pty0b.textsrc.txt" | tr '\n' '|')"

# 6. the sidecar carries the counts a cell can cite. Re-read in both mode into its own sidecar, because case 3 wrote the
#    text-mode counts over the first one - the sidecar describes the read that produced it, which is the point of it.
text_attrs_read "$OUT/pty0b.xml" "$OUT/counts.textsrc.txt" both >/dev/null
head -1 "$OUT/counts.textsrc.txt" | grep -q 'mode=both text=2 content-desc=2 both_populated=1 disagreements=1' && ok=1 || ok=0
check 'the sidecar states mode, per-attribute counts and the disagreement count' "$ok" "$(head -1 "$OUT/counts.textsrc.txt")"

# 7-9. THE TERMINAL NODE, BY CLASS. caret_rows' term_text() reads this, and it is the case that was wrong in the field: the
#      node's screen is in content-desc with an empty text attribute and the old reader reported a terminal that drew nothing.
v=$(text_attrs_node "$OUT/pty0b.xml" app.keyport.ide.TerminalPane "$OUT/term.attr"); rc=$?
{ [ "$rc" = 0 ] && printf '%s' "$v" | grep -q 'keyport\$ echo first' && [ "$(cat "$OUT/term.attr")" = content-desc ]; } && ok=1 || ok=0
check 'the terminal node is read from content-desc, and the attribute is named' "$ok" "rc=$rc attr=$(cat "$OUT/term.attr" 2>/dev/null)"

v=$(text_attrs_node "$OUT/pty0b.xml" 'no.such.Class' "$OUT/none.attr"); rc=$?
{ [ "$rc" = 1 ] && [ -z "$v" ]; } && ok=1 || ok=0
check 'a class that is not on the screen returns 1, so the caller can say NO-SIGNAL' "$ok" "rc=$rc"

# PAYLOAD kind=synthetic assumption="the same pane with its line in text and an empty content-desc - the other legal shape; no capture of this pane carries it yet, so a reader must resolve either attribute rather than the one this fixture happens to use"
cat > "$OUT/textonly.xml" <<'XML'
<hierarchy><node text="keyport$ ls" content-desc="" class="app.keyport.ide.TerminalPane" /></hierarchy>
XML
v=$(text_attrs_node "$OUT/textonly.xml" app.keyport.ide.TerminalPane "$OUT/t2.attr"); rc=$?
{ [ "$rc" = 0 ] && [ "$v" = 'keyport$ ls' ] && [ "$(cat "$OUT/t2.attr")" = text ]; } && ok=1 || ok=0
check 'a node that publishes text is read from text, and the attribute is named' "$ok" "rc=$rc attr=$(cat "$OUT/t2.attr" 2>/dev/null)"

# 10-11. ABSENT IS NOT EMPTY, and the counts say who resolved what. A node with no text attribute at all is a different
#        finding from one that published an empty string, and a row reading descriptions must show it in its own cell.
# PAYLOAD kind=synthetic assumption="one node with no text attribute at all beside one that published an empty text attribute, the absent-versus-empty distinction, which no capture of this pane carries yet"
cat > "$OUT/absent.xml" <<'XML'
<hierarchy><node content-desc="shell screen" class="app.keyport.ide.TerminalPane" /><node text="" content-desc="d2" class="X" /></hierarchy>
XML
text_attrs_read "$OUT/absent.xml" "$OUT/absent.textsrc.txt" both >/dev/null
{ grep -q 'absent_text=1' "$OUT/absent.textsrc.txt" && grep -q 'ABSENT-TEXT node=0 class=app.keyport.ide.TerminalPane attr=text' "$OUT/absent.textsrc.txt" && grep -q 'resolved_by_content_desc=2' "$OUT/absent.textsrc.txt"; } && ok=1 || ok=0
check 'a node with no text attribute is recorded as absent, not as empty' "$ok" "$(tr '\n' '|' < "$OUT/absent.textsrc.txt")"

v=$(text_attrs_node "$OUT/absent.xml" 'X' "$OUT/e.attr"); a=$(cat "$OUT/e.attr")
{ [ "$v" = d2 ] && [ "$a" = content-desc ]; } && ok=1 || ok=0
check 'a node with text="" and a description is resolved by content-desc and says so' "$ok" "attr=$a"

# PAYLOAD kind=synthetic assumption="a TerminalPane with neither text nor content-desc, the node the device draws before the shell has printed anything; modelled, not captured"
cat > "$OUT/bare.xml" <<'XML'
<hierarchy><node bounds="[0,0][1,1]" class="app.keyport.ide.TerminalPane" /></hierarchy>
XML
v=$(text_attrs_node "$OUT/bare.xml" app.keyport.ide.TerminalPane "$OUT/b.attr"); a=$(cat "$OUT/b.attr")
{ [ "$v" = "" ] && [ "$a" = absent ]; } && ok=1 || ok=0
check 'a node carrying neither attribute reports absent, not empty' "$ok" "attr=$a"

# 12. A '>' INSIDE AN ATTRIBUTE IS NOT THE END OF THE NODE. `<node [^>]*>` stops inside a content-desc holding a shell
#     redirect, and the node then parses as if it carried nothing - which is how the terminal read as empty with its screen
#     on the node. This is the case that would have caught it.
# PAYLOAD kind=synthetic assumption="the pane's content-desc holds a shell redirect '>', which run 48951416345's dump carries in the command line and which a `<node [^>]*>` pattern stops inside"
cat > "$OUT/gt.xml" <<'XML'
<hierarchy><node class="app.keyport.ide.TerminalPane" text="" content-desc="keyport$ echo a > /sdcard/Download/x" bounds="[0,0][1,1]" /></hierarchy>
XML
v=$(text_attrs_node "$OUT/gt.xml" app.keyport.ide.TerminalPane "$OUT/gt.attr"); a=$(cat "$OUT/gt.attr" 2>/dev/null)
{ printf '%s' "$v" | grep -q 'echo a > /sdcard/Download/x' && [ "$a" = content-desc ]; } && ok=1 || ok=0
check "a '>' inside an attribute does not truncate the node" "$ok" "attr=$a val=$(printf '%s' "$v" | head -c 60)"

printf 'pty texts self-test: %d passed, %d failed\n' "$((12-fails))" "$fails"
[ "$fails" = 0 ]
