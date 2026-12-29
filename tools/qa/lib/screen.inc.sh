# screen.inc.sh - reading a screen and answering it: one dump as text, the editor's status line, a tap by text, a
# count of what a dump carries.
#
# WHY THIS IS AN INCLUDE. lib/ready.inc.sh's own header names the helpers its cold start expects from the calling
# script - "txt (types text), ctrl (a named key combination), status (the dump's Ln N, Col ...)" - and it calls texts()
# and tapt() on its own paths (dismiss_welcome, the ANR retry). Two drivers defined their own copies of the three, line
# for line, and lib_closure_check found a third that defined none and would have died at ready.inc.sh:97 with "texts:
# command not found" - after the cold start had already been reported as done. One copy, sourced by every driver that
# wants it, is what stops the three from drifting and stops a driver from calling a helper nobody defined.
#
# WHAT IT NEEDS FROM THE DRIVER: $OUT (where the dumps live), and lib/dump.inc.sh for dump_to(), which is the certified
# dump - it deletes the device file and the local copy first, so a failed uiautomator run cannot hand back the previous
# screen. tapt() also uses _anr_tap_text() from lib/anr.inc.sh, so source that first.
#
# IT SOURCES lib/text_attrs.inc.sh ITSELF, because every read here goes through it and a driver that had to remember
# would be a driver that could forget: the read that matters is the one every caller gets.
. "$(dirname "${BASH_SOURCE[0]}")/text_attrs.inc.sh"
# AND keycodes.inc.sh, FOR THE TWO INPUT HELPERS BELOW. ctrl() has to turn a chord's final key into a KeyEvent code, and
# the map that does it lives in one place for the reason its own header gives: a hand-copied map that goes empty makes a
# row press nothing and look like it measured a chord.
. "$(dirname "${BASH_SOURCE[0]}")/keycodes.inc.sh"

# The whole dump's text attributes, one per line. Returns non-zero when the dump could not be certified, and prints
# nothing then: a reader that gets an empty string knows the screen was never read.
#
# IT READS THROUGH lib/text_attrs.inc.sh, NOT WITH A GREP OVER text="...". The grep was the defect that library exists to
# replace, and this include reintroduced it when it was written: `grep -o 'text="[^"]*"'` cannot see a value carrying an
# escaped newline (it reads one line and stops), and it cannot see a node that publishes its content in content-desc and
# leaves text empty - which is exactly the terminal pane (run 48951416345's PTY0b.xml holds the whole visible shell screen
# in content-desc). The library unescapes, keeps both attributes, and writes a sidecar recording which one each line came
# from, so a cell can say where its text came from instead of implying it.
#
# MODE. The default is `text`, which is what the grep did - a claim about what a node DISPLAYS. A driver that wants a
# surface that may publish either asks for `both` by passing it, and then a content-desc-only node is read too.
screen() { dump_to "$1" || return 1; text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" "${2:-text}"; }

# The same read under the name lib/ready.inc.sh calls it by. Kept as a name rather than an alias so a driver can see
# in one grep which of its calls the cold start depends on.
texts() { screen "$1" "${2:-text}"; }

# The editor's status bar: "Ln N, Col M", or empty when the screen has no editor.
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }

# ready.inc.sh's cold start TYPES A CHARACTER AND SENDS Ctrl+A, and its header names both as helpers it needs from the
# calling script. ctrl() lives here, beside the rest of that contract, so a driver sources one file instead of carrying a
# private copy: 4 drivers had no ctrl(), which lib_closure_check could not see until it read the source lines and the
# command words this tree actually writes. A driver that has its own ctrl() defines it after this file is sourced.
#
# txt() USED TO BE DEFINED HERE TOO, and that was a second definition of a name lib/type_text.inc.sh owns. Bash takes the
# last sourced one, so in the 17 drivers that source this file after type_text.inc.sh the copy below won and TXT_WAIT was
# ignored - nine of them set 0.7 and got 0.8. dupdef_check caught it as `txt is defined 2 times`. This file now sources
# the owner instead, so a driver that sources only screen.inc.sh still has a txt() and a driver that sets TXT_WAIT keeps it.
. "$(dirname "${BASH_SOURCE[0]}")/type_text.inc.sh"

# ctrl NAME: the chord's final key is a name (a, tab, enter, ...), never a raw code, because that is what ready.inc.sh
# passes and what the map in keycodes.inc.sh speaks. CTRL is the modifier code the drivers already set (113).
ctrl() { local k; k=$(keycode_of "$1") || return 1; ${ADB:-adb} shell input keycombination "${CTRL:-113}" "$k"; }

# A tap on the first node whose text matches, from a dump taken at this moment. Returns 1 when no node matches, which a
# caller must read as "the thing I meant to tap is not on screen" rather than as a failed tap.
tapt() { # dumpname, ERE
  texts "$1" >/dev/null || return 1
  _anr_tap_text "$OUT/$1.xml" "$2" || return 1
  sleep 1.5; return 0; }

# A TAP THAT LANDED IS NOT A SCREEN THAT CHANGED. tapt() returns 0 when the node it matched was on screen and the tap was
# sent - it cannot see whether anything happened. On 2026-12-27 f16_preview_rows' open_md tapped a node that was there
# (grep -c f16c tree.xml = 1, tapt returned 0) and the screen never moved: ed.xml and tree.xml were the same md5
# (d2d4e93a...) 25 seconds apart, and the row wrote "did not open as a markdown buffer" - a sentence about the product for
# something that happened in the tool. Fifteen of seventeen rows in that leg were judged that way.
#
# SO THE EFFECT IS THE MEASUREMENT, NOT THE EXIT STATUS: a dump before, the tap, a dump after, and the two compared. The
# dumps are the certified ones (dump_to deletes the device file and the local copy first), so an unchanged md5 is the
# screen and not a stale file.
#
# 0 the screen changed; 1 it did not (the row must abstain, not judge); 2 a read failed. TAP_EFFECT_WHY carries the
# sentence either way, and it names the node and both dumps so a reader can open them.
tapt_effect() { # <dumpname> <ERE>
  local d=$1 pat=$2 before after
  TAP_EFFECT_WHY=""
  tapt "$d" "$pat" || { TAP_EFFECT_WHY="the tap on '$pat' could not be made: the node was not on screen in $d.xml, so nothing was pressed"; return 2; }
  before=$(md5sum "$OUT/$d.xml" 2>/dev/null | cut -d' ' -f1)
  [ -n "$before" ] || { TAP_EFFECT_WHY="the screen before the tap on '$pat' could not be read: $OUT/$d.xml is missing or unreadable"; return 2; }
  texts "$d-after" >/dev/null || { TAP_EFFECT_WHY="the screen after the tap on '$pat' could not be read, so whether it changed is unknown"; return 2; }
  after=$(md5sum "$OUT/$d-after.xml" 2>/dev/null | cut -d' ' -f1)
  [ -n "$after" ] || { TAP_EFFECT_WHY="the screen after the tap on '$pat' could not be read: $OUT/$d-after.xml is missing or unreadable"; return 2; }
  if [ "$before" = "$after" ]; then
    TAP_EFFECT_WHY="the tap on '$pat' did not change the screen ($before before and after, dumps $d.xml and $d-after.xml) - this is the tool, not the product, so the row has no reading"
    return 1
  fi
  return 0
}

# How many times a pattern appears in captured dump text. `grep -o | wc -l`, never `grep -c`: a dump is one line, so -c
# answers 1 for anything it finds at all, and a count that cannot tell 0 from 1 makes every row that uses it unable to
# fail.
cnt() { printf '%s\n' "$1" | grep -o -- "$2" | wc -l; }
