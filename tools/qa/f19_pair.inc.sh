#!/usr/bin/env bash
# F19 line-ending pair, shared by run_f01_f22.sh (the shipped row) and f19_pair_rows.sh (the control build).
# The body below is moved verbatim from run_f01_f22.sh: a control run and the shipped row must be the same code,
# and a copy of a row proves nothing about the row that ships.
f19_pair() {
# F19 line endings, BOTH directions, through the Change-line-ending command - the only path that puts an ending in
# the buffer. The two rows above open an LF buffer and save it, so encode behaves and this command's own silent
# corruption (a CRLF buffer written as CR CR LF, a CRLF buffer written into an LF file with its CRs) is invisible
# to them. The pair is the anti-fake: a converter that does nothing passes neither direction, one that strips every
# CR passes only the second, one that doubles CRs fails both. Bytes are read back from the file on disk, not from
# the status bar, which does not display the ending (MainActivity.statusText, :83-86).
# bare LF, CRLF, and CR total. The third number is the one that matters: "0 3" is true both of a correct
# CRLF file and of the CR CR LF a buffer-shape bug writes (\r\r\n counts once as CRLF and leaves no bare LF),
# so a two-number count cannot tell the fixed bytes from the corrupted ones it exists to catch.
EOLBYTES() { adb exec-out cat "/sdcard/Download/$1" | python3 -c "import sys;d=sys.stdin.buffer.read();print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'), d.count(b'\r'))"; }
# Write proof for the local path, the way the CRLF row above proves its save with 'zz'. write() arms the same
# conflict guard the remote path has (MainActivity.write, ExternalChange.conflict) and returns without writing, so
# a save that never happened must read NO-SIGNAL, not FAIL on the feature.
ZZMARK() { adb exec-out cat "/sdcard/Download/$1" | python3 -c "import sys;print(b'zz' in sys.stdin.buffer.read())"; }
printf 'lf1\nlf2\nlf3\n' > /tmp/lfonly.txt; adb push /tmp/lfonly.txt /sdcard/Download/lfonly.txt >/dev/null
LFPRE=$(EOLBYTES lfonly.txt)
saf_open lfonly.txt 4; adb shell input tap 400 700; sleep 1
cshift p; sleep 2; txt "line endings"; sleep 2
# The palette entry is "Edit: Line Endings -> CRLF", but the dump is XML and carries it as "&gt;", and
# tap_text matches its ERE against the raw text attribute. A pattern written with a literal "->" matches
# nothing at all, the tap silently does not happen, and the row then reports NO-SIGNAL for a command that was
# sitting on the screen - which is exactly what this row did on three control legs before the pattern was
# written in the escaped form. Patterns here match the dump, not the source.
EOLT=0; tapt e19p 'Edit: Line Endings -&gt; CRLF' && { sleep 1; EOLT=$(texts e19t | grep -c 'Line endings: CRLF' || true); }
CE; txt "zz"; ctrl s; sleep 4; LFA=$(EOLBYTES lfonly.txt); LFZ=$(ZZMARK lfonly.txt)
if [ "$LFPRE" != "3 0 0" ]; then
  resn F19 "not reached: the LF fixture was not 3 bare LF / 0 CRLF / 0 CR before the edit (was '$LFPRE')" "pushed lf1/lf2/lf3 with LF endings"
elif [ "$EOLT" = 0 ]; then
  resn F19 "not reached: the palette never ran 'Edit: Line Endings -> CRLF' (no 'Line endings: CRLF' toast in the dump after the tap)" "e19p.xml e19t.xml"
elif [ "$LFZ" != "True" ]; then
  resn F19 "not reached: Ctrl+S did not write (no 'zz' marker in the file on disk afterwards, so the save returned early - conflict guard or no-write path)" "see e19t.xml; bytes '$LFA'"
else
  res F19 "Edit: Line Endings -> CRLF then Ctrl+S writes one CRLF per line, no bare LF and no doubled CR (bare LF, CRLF, CR before: '$LFPRE'; after: '$LFA'; expect '0 3 3')" $([ "$LFA" = "0 3 3" ] && echo 1 || echo 0) "toast nodes: $EOLT; zz: $LFZ; see e19t.xml"
fi
printf 'cr1\r\ncr2\r\n' > /tmp/crlfr.txt; adb push /tmp/crlfr.txt /sdcard/Download/crlfr.txt >/dev/null
CRPRE=$(EOLBYTES crlfr.txt)
saf_open crlfr.txt 4; adb shell input tap 400 700; sleep 1
cshift p; sleep 2; txt "line endings"; sleep 2
EOLT2=0; tapt e19p2 'Edit: Line Endings -&gt; LF' && { sleep 1; EOLT2=$(texts e19t2 | grep -c 'Line endings: LF' || true); }
CE; txt "zz"; ctrl s; sleep 4; CRA=$(EOLBYTES crlfr.txt); CRZ=$(ZZMARK crlfr.txt)
if [ "$CRPRE" != "0 2 2" ]; then
  resn F19 "not reached: the CRLF fixture was not 0 bare LF / 2 CRLF / 2 CR before the edit (was '$CRPRE')" "pushed cr1/cr2 with CRLF endings"
elif [ "$EOLT2" = 0 ]; then
  resn F19 "not reached: the palette never ran 'Edit: Line Endings -> LF' (no 'Line endings: LF' toast in the dump after the tap)" "e19p2.xml e19t2.xml"
elif [ "$CRZ" != "True" ]; then
  resn F19 "not reached: Ctrl+S did not write (no 'zz' marker in the file on disk afterwards, so the save returned early - conflict guard or no-write path)" "see e19t2.xml; bytes '$CRA'"
else
  res F19 "Edit: Line Endings -> LF then Ctrl+S writes no CR at all (bare LF, CRLF, CR before: '$CRPRE'; after: '$CRA'; expect '2 0 0')" $([ "$CRA" = "2 0 0" ] && echo 1 || echo 0) "toast nodes: $EOLT2; zz: $CRZ; see e19t2.xml"
fi
}
