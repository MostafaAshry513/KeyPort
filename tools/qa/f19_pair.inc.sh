#!/usr/bin/env bash
# F19 line-ending pair, shared by run_f01_f22.sh (the shipped row) and f19_pair_rows.sh (the control build).
# The body below is moved verbatim from run_f01_f22.sh: a control run and the shipped row must be the same code,
# and a copy of a row proves nothing about the row that ships.
f19_pair() {
# Every dump below is this row's, so a failure line in $OUT/dump-stats.txt says row=F19 rather than naming a dump file
# whose row the reader has to reconstruct.
dump_row F19
# F19 line endings, BOTH directions, through the Change-line-ending command - the only path that puts an ending in
# the buffer. The two rows above open an LF buffer and save it, so encode behaves and this command's own silent
# corruption (a CRLF buffer written as CR CR LF, a CRLF buffer written into an LF file with its CRs) is invisible
# to them. The pair is the anti-fake: a converter that does nothing passes neither direction, one that strips every
# CR passes only the second, one that doubles CRs fails both. Bytes are read back from the file on disk, not from
# the status line: the status line says which ending the buffer carries, which is how the row proves the command ran,
# but only the bytes on disk tell CRLF from the CR CR LF a buffer-shape bug writes.
# bare LF, CRLF, and CR total. The third number is the one that matters: "0 3" is true both of a correct
# CRLF file and of the CR CR LF a buffer-shape bug writes (\r\r\n counts once as CRLF and leaves no bare LF),
# so a two-number count cannot tell the fixed bytes from the corrupted ones it exists to catch.
# The ending the status line shows, read out of a dump: "Plain text   Ln 4, Col 1   UTF-8  CRLF   darcula   ...".
# This is the row's proof that the Change-line-ending command ran, and it replaces a proof that could not fail: the
# command raises a Toast ("Line endings: CRLF (applied on save)", MainActivity.setEol), a Toast is not in the
# accessibility tree, so counting 'Line endings: CRLF' in the dump returned 0 on every build and both directions
# reported NO-SIGNAL for a command that had run. The dumps from run 47717840470 show the status line flipping
# "UTF-8  LF" before the tap to "UTF-8  CRLF" after it, and back to "UTF-8  LF" for the reverse command.
# Three things it does not do, all of them fail-safe rather than wrong:
#  - it needs a token after the ending. A status line whose last field is the ending reads NONE, which the row treats as
#    NO-SIGNAL. The theme field always follows today.
#  - it takes the first "Ln x, Col y" in the dump, so in a split pane whose inactive status line comes first it reads the
#    other pane. F19 does not run in a split; any row that reuses this in one has to scope the dump first.
#  - the status line puts the encoding, two spaces, then the ending: "CP1252  CRLF", and "UTF-16LE BOM  CRLF" has one
#    space before BOM and two after. A label match that assumes one space between label and ending misses CP1252.
#    This reads the ending as its own field, so it is unaffected.
# What sits between the position and the encoding is NOT fixed, and a pattern that assumes it is reads nothing on half
# the tabs: a local file reads "Ln 4, Col 1   UTF-8  LF" and a REMOTE one reads "Ln 3, Col 3   remote   CP1252  CRLF".
# The first version of this pattern went straight from the position to the label, so it returned NONE on every remote
# tab - a helper validated on local dumps and then pointed at a remote one. The gap is matched as "anything that is not
# a quote or a tag, up to 80 characters", and the label is still a capture so a caller can take it (group 1) as well as
# the ending (group 2). Checked against both populations: F19's local dumps from run 47718616438 (UTF-8 LF, UTF-8 CRLF,
# UTF-8 CRLF, UTF-8 LF) and R-ENC's remote dumps from run 47718816412 (CP1252 CRLF on all four).
EOLSTATUS() { python3 - "$1" <<'PYE'
import re,sys
try: d=open(sys.argv[1],errors='replace').read()
except OSError: print('NONE'); raise SystemExit
m=re.search(r'Ln \d+, Col \d+[^"<]{0,80}?([A-Za-z0-9-]+(?: BOM)?)\s+(CRLF|LF|CR)\s', d)
print(m.group(2) if m else 'NONE')
PYE
}
# The same reading, but it says WHICH state the editor is in when there is no ending to read, because "the command did
# not take" and "no file was ever open" are different findings and only one of them means the row could not measure.
# NOSTATUS: no "Ln x, Col y" anywhere in the dump - the editor was not showing. NOFILE: a position but no encoding
# field, which is the empty start screen ("Plain text   Ln 1, Col 1   darcula ..."), so the fixture never opened.
# Anything else is the ending itself, and that is the only state in which the tap below can be judged.
EOLSTATE() { python3 - "$1" <<'PYF'
import re,sys
try: d=open(sys.argv[1],errors='replace').read()
except OSError: print('NOSTATUS'); raise SystemExit
if not re.search(r'Ln \d+, Col \d+', d): print('NOSTATUS'); raise SystemExit
m=re.search(r'Ln \d+, Col \d+[^"<]{0,80}?([A-Za-z0-9-]+(?: BOM)?)\s+(CRLF|LF|CR)\s', d)
print(m.group(2) if m else 'NOFILE')
PYF
}
. "$(dirname "${BASH_SOURCE[0]}")/lib/editor_point.inc.sh"   # the editor tap point, read from the dump instead of 400 700
. "$(dirname "${BASH_SOURCE[0]}")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
# THE TAP AFTER THE OPEN IS DERIVED, NOT 400 700. 400 700 is a point in a 1080x2400 screen: on another geometry it misses
# the editor, no keyboard appears, and the row reports a status line the app never had a chance to draw. The point is now
# the middle of the app's own CodeEditor node from a dump taken at that moment, and a dump without one taps nothing and
# says why.
# Open the fixture and make sure the editor is showing it. Two picker failures show up here and neither is the feature:
# the picker can hang and leave its ANR dialog ("Files isn't responding") over the editor, which reads NOSTATUS, or it
# can return without handing the file over, which reads NOFILE on the empty start screen. Run 47721453042 hit the second
# on one leg and run 47722575092 hit the first on another, so a leg that reports either is a leg that measured nothing.
# One retry, after dismissing the dialog, turns a hung picker into a slower row instead of a NO-SIGNAL.
# It prints "state retries", and the row puts the retry count in its evidence: a run that needed the retry says so, so a
# retry can never quietly turn a flake into a green.
# OPEN_OFF=1 skips the FORWARD open only (the call with no dump suffix) and leaves the start screen, which is how the
# precondition is demonstrated on demand rather than waiting for the emulator to flake: that row must then report NOFILE
# and NO-SIGNAL naming the fixture, while the reverse direction still opens its own fixture and passes. One of two, on
# purpose, so the required-PASS count has something to red on.
openfix() { # file  expected-state  dump-suffix
  # OPEN_OFF starts the app and skips only the file open: without the fresh() that saf_open does, the leg leaves the app
  # in whatever state the snapshot had it, and the row then ends with a pidof that finds nothing, which resn turns into
  # FAIL - a demonstration leg that reports the wrong verdict. The state being demonstrated is "app up, no file open".
  if [ "${OPEN_OFF:-0}" = 1 ] && [ -z "$3" ]; then fresh; sleep 1; echo "NOFILE 0"; return; fi
  local r=0
  # OPEN_FAIL_ONCE=1 makes the FORWARD open fail on purpose - no open at all - so the retry path below has to fix it and
  # the row must report "open retries: 1". A retry that has never fired is a retry nobody has seen work, and this is the
  # deterministic way to see it instead of waiting for the picker to hang.
  if [ "${OPEN_FAIL_ONCE:-0}" = 1 ] && [ -z "$3" ]; then
    : # the forced failure: leave the start screen, so the state below cannot match and the retry has to open for real
  else
    saf_open "$1" 4; tap_editor "e19tap$3" || echo "  $EDITOR_TAP_WHY" >&2; sleep 1
  fi
  # A dump that cannot be certified is not "the fixture was not open": it is a screen nobody read. It says DUMPFAIL so
  # the row reports the dump and the reason it gave, not the file it was supposed to be showing.
  if ! dump "e19f$3" >/dev/null; then echo "DUMPFAIL $(dump_reason)"; return; fi
  local st; st=$(EOLSTATE "$OUT/e19f$3.xml")
  if [ "$st" != "$2" ]; then
    r=1
    tapt "anr$3" '^Wait$|^OK$' >/dev/null 2>&1 || true
    adb shell am force-stop com.google.android.documentsui >/dev/null 2>&1 || true
    sleep 2
    saf_open "$1" 4; tap_editor "e19tap${3}r" || echo "  $EDITOR_TAP_WHY" >&2; sleep 1
    if ! dump "e19f$3" >/dev/null; then echo "DUMPFAIL $(dump_reason)"; return; fi
    st=$(EOLSTATE "$OUT/e19f$3.xml")
  fi
  echo "$st $r ${SAF_OPEN_FAIL_ANY:-0}"
}
EOLBYTES() { adb exec-out cat "/sdcard/Download/$1" | python3 -c "import sys;d=sys.stdin.buffer.read();print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'), d.count(b'\r'))"; }
# Write proof for the local path, the way the CRLF row above proves its save with 'zz'. write() arms the same
# conflict guard the remote path has (MainActivity.write, ExternalChange.conflict) and returns without writing, so
# a save that never happened must read NO-SIGNAL, not FAIL on the feature.
ZZMARK() { adb exec-out cat "/sdcard/Download/$1" | python3 -c "import sys;print(b'zz' in sys.stdin.buffer.read())"; }
printf 'lf1\nlf2\nlf3\n' > /tmp/lfonly.txt; fixture_push /tmp/lfonly.txt lfonly.txt
LFPRE=$(EOLBYTES lfonly.txt)
# Is a file actually open before the palette is asked to act on one? Without this the leg that never opened the fixture
# reported "the command did not take", which points at the command. Run 47721453042's force-crlf leg is the case: its
# palette dump held one position and no encoding field, the empty start screen, and e19t.xml was never written because
# the tap never landed. openfix opens, checks, and retries once past a hung picker.
FS=$(openfix lfonly.txt LF ""); FSTATE=${FS%% *}; FS=${FS#* }; FRETRY=${FS%% *}; FOPEN=${FS#* }
[ "$FOPEN" = 1 ] || FOPEN=""   # the note is appended only when the picker really did tap the fixture and nothing opened
# openfix runs in a command substitution, so a variable it sets is gone by the time we read it: the reason comes back in its
# OUTPUT. A DUMPFAIL line carries "DUMPFAIL <reason>" and nothing else, which is what keeps this parenthetical from printing
# empty exactly when it matters.
case "$FS" in DUMPFAIL\ *) FSTATE=DUMPFAIL; FRETRY=0; DUMPWHY=${FS#DUMPFAIL } ;; esac
cshift p; sleep 2; txt "line endings"; sleep 2
# The palette entry is "Edit: Line Endings -> CRLF" and that is how the pattern is written, because tap_text
# unescapes the dump's text attribute before matching. It did not always: the dump is XML and carries "&gt;",
# so a literal "->" matched nothing, the tap silently did not happen, and this row reported NO-SIGNAL for a
# command that was sitting on the screen - on every leg of every run until the helper was fixed.
# tapt dumps first and taps second, so the before-value is read from the dump it captured - after the tap, not before
# it. The first version read e19p.xml before tapt had written it and recorded NONE on every leg of run 47718616438.
tapt e19p 'Edit: Line Endings -> CRLF'; TAPOK=$?
EOLB=$(EOLSTATUS "$OUT/e19p.xml"); EOLA=NONE
DUMPT=0; [ "$TAPOK" = 0 ] && { sleep 1; dump e19t >/dev/null || DUMPT=1; EOLA=$(EOLSTATUS "$OUT/e19t.xml"); }
CE; txt "zz"; ctrl s; sleep 4; LFA=$(EOLBYTES lfonly.txt); LFZ=$(ZZMARK lfonly.txt)
if [ "$LFPRE" != "3 0 0" ]; then
  resn F19-LF "not reached: the LF fixture was not 3 bare LF / 0 CRLF / 0 CR before the edit (was '$LFPRE')" "pushed lf1/lf2/lf3 with LF endings"
elif [ "$FSTATE" != "LF" ]; then
  resn F19-LF "not reached: the LF fixture was not open in the editor before the palette opened (status line state '$FSTATE'; expect 'LF', got NOFILE if a position but no encoding, which is the empty start screen, NOSTATUS if the editor was not showing, or DUMPFAIL if the dump itself could not be certified ($DUMPWHY); open retries: $FRETRY${FOPEN:+; the picker tapped lfonly.txt and the editor showed no status line after it, so the app was asked for the file and did not open it - R01-SAF-OPEN carries that as a FAIL})" "e19f.xml e19p.xml"
elif [ "$TAPOK" = 2 ]; then
  resn F19-LF "not reached: the palette dump could not be certified, so the tap was never attempted ($(dump_reason))" "e19p.xml"
elif [ "$TAPOK" = 1 ]; then
  # THE PALETTE WAS READ AND THE ROW WAS NOT IN IT. rc 2 above is "the screen could not be read"; this is "the screen was
  # read and does not carry the command", and the two send a reader to different places - the dump, or the palette's
  # contents. They were the same verdict until 2026-12-25: a missing menu entry fell through to the product failure below.
  resn F19-LF "not reached: the palette was read and carried no 'Edit: Line Endings -> CRLF' row, so the tap had nothing to hit (e19p.xml)" "e19p.xml"
elif [ "$DUMPT" = 1 ]; then
  resn F19-LF "not reached: the dump after the palette tap could not be certified ($(dump_reason))" "e19t.xml"
elif [ "$EOLA" != "CRLF" ]; then
  resn F19-LF "not reached: 'Edit: Line Endings -> CRLF' did not take (status line read '$EOLB' before the tap, '$EOLA' after; expect LF then CRLF)" "e19p.xml e19t.xml"
elif [ "$LFZ" != "True" ]; then
  resn F19-LF "not reached: Ctrl+S did not write (no 'zz' marker in the file on disk afterwards, so the save returned early - conflict guard or no-write path)" "see e19t.xml; bytes '$LFA'"
else
  res F19-LF "Edit: Line Endings -> CRLF then Ctrl+S writes one CRLF per line, no bare LF and no doubled CR (bare LF, CRLF, CR before: '$LFPRE'; after: '$LFA'; expect '0 3 3')" $([ "$LFA" = "0 3 3" ] && echo 1 || echo 0) "status line: $EOLB -> $EOLA; zz: $LFZ; open retries: $FRETRY; see e19t.xml"
fi
printf 'cr1\r\ncr2\r\n' > /tmp/crlfr.txt; fixture_push /tmp/crlfr.txt crlfr.txt
CRPRE=$(EOLBYTES crlfr.txt)
FS2=$(openfix crlfr.txt CRLF 2); FSTATE2=${FS2%% *}; FS2=${FS2#* }; FRETRY2=${FS2%% *}; FOPEN2=${FS2#* }
[ "$FOPEN2" = 1 ] || FOPEN2=""
case "$FS2" in DUMPFAIL\ *) FSTATE2=DUMPFAIL; FRETRY2=0; DUMPWHY=${FS2#DUMPFAIL } ;; esac
cshift p; sleep 2; txt "line endings"; sleep 2
tapt e19p2 'Edit: Line Endings -> LF'; TAPOK2=$?
EOLB2=$(EOLSTATUS "$OUT/e19p2.xml"); EOLA2=NONE
DUMPT2=0; [ "$TAPOK2" = 0 ] && { sleep 1; dump e19t2 >/dev/null || DUMPT2=1; EOLA2=$(EOLSTATUS "$OUT/e19t2.xml"); }
CE; txt "zz"; ctrl s; sleep 4; CRA=$(EOLBYTES crlfr.txt); CRZ=$(ZZMARK crlfr.txt)
if [ "$CRPRE" != "0 2 2" ]; then
  resn F19-CRLF "not reached: the CRLF fixture was not 0 bare LF / 2 CRLF / 2 CR before the edit (was '$CRPRE')" "pushed cr1/cr2 with CRLF endings"
elif [ "$FSTATE2" != "CRLF" ]; then
  resn F19-CRLF "not reached: the CRLF fixture was not open in the editor before the palette opened (status line state '$FSTATE2'; expect 'CRLF', got NOFILE if a position but no encoding, which is the empty start screen, NOSTATUS if the editor was not showing, or DUMPFAIL if the dump itself could not be certified ($DUMPWHY); open retries: $FRETRY2${FOPEN2:+; the picker tapped crlfr.txt and the editor showed no status line after it, so the app was asked for the file and did not open it - R01-SAF-OPEN carries that as a FAIL})" "e19f2.xml e19p2.xml"
elif [ "$TAPOK2" = 2 ]; then
  resn F19-CRLF "not reached: the palette dump could not be certified, so the tap was never attempted ($(dump_reason))" "e19p2.xml"
elif [ "$TAPOK2" = 1 ]; then
  resn F19-CRLF "not reached: the palette was read and carried no 'Edit: Line Endings -> LF' row, so the tap had nothing to hit (e19p2.xml)" "e19p2.xml"
elif [ "$DUMPT2" = 1 ]; then
  resn F19-CRLF "not reached: the dump after the palette tap could not be certified ($(dump_reason))" "e19t2.xml"
elif [ "$EOLA2" != "LF" ]; then
  resn F19-CRLF "not reached: 'Edit: Line Endings -> LF' did not take (status line read '$EOLB2' before the tap, '$EOLA2' after; expect CRLF then LF)" "e19p2.xml e19t2.xml"
elif [ "$CRZ" != "True" ]; then
  resn F19-CRLF "not reached: Ctrl+S did not write (no 'zz' marker in the file on disk afterwards, so the save returned early - conflict guard or no-write path)" "see e19t2.xml; bytes '$CRA'"
else
  res F19-CRLF "Edit: Line Endings -> LF then Ctrl+S writes no CR at all (bare LF, CRLF, CR before: '$CRPRE'; after: '$CRA'; expect '2 0 0')" $([ "$CRA" = "2 0 0" ] && echo 1 || echo 0) "status line: $EOLB2 -> $EOLA2; zz: $CRZ; open retries: $FRETRY2; see e19t2.xml"
fi
}
