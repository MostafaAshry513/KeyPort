#!/usr/bin/env bash
# LARGE FILES AND ENCODING: "IT OPENED" IS NOT "IT WORKS", AND A HASH IS ONLY EVIDENCE IF THE SAVE HAPPENED.
#
# Five rows, written so that the empty read and the no-op cannot agree with them:
#   BIG-CAP        a file over the cap opens as a capped preview, the app reports how many bytes it loaded, and the file's bytes are
#                  untouched. The cap comes from the app's own report, never from a literal here, or a config change would red a
#                  correct build; and the fixture's size is asserted to exceed the cap, because "loaded == cap" cannot fail otherwise.
#   BIG-SCROLL     a line far past the window can be reached and shows that line's exact text, with the run's tag in it so a stale
#                  screen cannot satisfy it, and the app's reported window range says the line is inside it.
#   BIG-NO-EDIT    editing a capped file is refused AND the keystroke is proven to have landed first - a hash that did not change also
#                  holds when the key never arrived, which is the dropped-key shape from this morning.
#   ENC-ROUNDTRIP  a CRLF+BOM file opened and saved unchanged is byte-identical, and the save is a required witness (the app's own
#                  save event with its id and device clock) because no save and a byte-exact save both leave the hash unchanged.
#   ENC-REMOTE     the same round trip over SFTP is byte-identical on the server, with the path hashed on the server asserted to be the
#                  path the app wrote, read from the app's own save event rather than assumed here.
#
# THE EVENTS THESE NEED AND THIS BUILD DOES NOT HAVE. On 2026-12-13 the app's status channel carries folder.*, term.*, tree.*, git.*,
# lsp.*, fold.* and the rest of that family. It carries no id for a capped open, a window range, a refusal to edit, or a save. Each row
# below names the id it requires and stops NO-SIGNAL when it is absent: the product change that emits the event is the row's
# precondition, and a row that guessed at the feature from a screen would pass on a view that never loaded.
#
# Usage: bigfile_rows.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-bigfile-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/provenance.inc.sh"

# resn IS NOT IN THIS LIST: it is defined below in this script (see the note in persist_rows.sh, same failure at 12:41).
for _fn in dump row_flatten res stamp_provenance; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so a lib was not sourced" >&2; exit 3; }
done
stamp_provenance
# THE HEADER GOES AFTER THE STAMP. Written first, the stamp landed between the separator row and the first data row, which ends
# the markdown table and orphans every row below it (the merge's line parser still found them, which is why nothing went red).
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

CTRL=113; SHIFT=59; ENTER=66; DOWN=20
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; back) set -- 4 ;; esac; adb shell input keyevent "$1"; }
ctrl() { adb shell input keycombination $CTRL "$1"; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
dev_now() { adb shell date +%s 2>/dev/null | tr -d '\r'; }
dev_sha() { adb shell "sha256sum '$1' 2>/dev/null" | tr -d '\r' | awk '{print $1}'; }
dev_size() { adb shell "stat -c %s '$1' 2>/dev/null" | tr -d '\r'; }
# THE CAPTURE IS CUMULATIVE AND adb logcat -c DOES NOT TRUNCATE IT. The file is opened once and every row appends to it, so a bare
# `grep -m1 id=X` reads the FIRST match in the whole run - which on 2026-12-13 made BIG-NO-EDIT's key proof match BIG-SCROLL's Ctrl+G,
# ENC-REMOTE's save witness match ENC-ROUNDTRIP's save of the same filename, and BIG-SCROLL's window match BIG-CAP's open. Every read
# below is scoped to a mark taken immediately before the action it judges.
mark_log() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '; }
ev_since() { # mark, id : the first line after the mark carrying id=<id>
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 "id=$2" | tr -d '\r'; }
grep_since() { # mark, regex : the first line after the mark matching the regex
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 -E "$2" | tr -d '\r'; }
ev_last_since() { # mark, id : the LAST line after the mark carrying id=<id>
  # FOR AN EVENT THAT FIRES REPEATEDLY AND WHOSE EARLIER LINES ARE STILL CORRECT-BUT-STALE. file.window is emitted on a redraw as well
  # as on a scroll, so the first one after a mark taken before Ctrl+G can describe the pre-scroll view and fail containment for the
  # harness's reason. The last one in the window is the state the row actually saw, and a redraw after the scroll is still a correct
  # window for this check.
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep "id=$2" | tail -1 | tr -d '\r'; }
count_since() { # mark, id : how many lines after the mark carry id=<id>
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c "id=$2"; }

ev_field() { # line, field : the value of key=value in that line
  printf '%s' "$1" | tr ' ' '\n' | sed -n "s/^$2=//p" | head -1; }

ROWS=(BIG-CAP BIG-SCROLL BIG-NO-EDIT ENC-ROUNDTRIP ENC-REMOTE)
declare -A FEAT=(
 ['BIG-CAP']='a file larger than the cap opens as a capped preview, the app reports the bytes it loaded and the cap it applied, and the file on disk is not rewritten by opening it'
 ['BIG-SCROLL']='a line far past the first window can be reached by keyboard and shows that line text with the run tag in it, and the app reported window says the line is inside it'
 ['BIG-NO-EDIT']='editing a capped file is refused after the keystroke is proven to have landed, and the bytes on disk are unchanged'
 ['ENC-ROUNDTRIP']='a CRLF file with a BOM opened and saved unchanged is byte-identical on the device, with the app own save event as the witness that a save happened at all'
 ['ENC-REMOTE']='the same round trip over SFTP is byte-identical on the server, at the path the app says it wrote'
)
caption_selftest() {
  local r k bad=0
  for r in "${ROWS[@]}"; do [ -n "${FEAT[$r]:-}" ] || { printf 'FATAL: row %s has no caption of its own\n' "$r" >&2; bad=1; }; done
  for k in "${!FEAT[@]}"; do case " ${ROWS[*]} " in *" $k "*) ;; *) printf 'FATAL: caption %s belongs to no row\n' "$k" >&2; bad=1 ;; esac; done
  [ "$bad" = 0 ] || exit 3
}
caption_audit() {
  local r bad=0; : > "$OUT/caption-audit.txt"
  for r in "${ROWS[@]}"; do
    grep -F -- "| $r | ${FEAT[$r]} |" "$OUT/results.md" >/dev/null 2>&1 || { printf 'caption audit: row %s was not emitted with its own caption\n' "$r" >> "$OUT/caption-audit.txt"; bad=1; }
  done
  [ "$bad" = 0 ] && printf 'caption audit: every row was emitted with its own sentence\n' >> "$OUT/caption-audit.txt"
  return 0
}
caption_selftest
STAGE=0
# A ROW ID IS WRITTEN ONCE: the same guard persist_rows.sh carries, so a row recorded out of order can never be emitted twice.
WROTE=" "
mark_written() { WROTE="$WROTE$1 "; }
written() { case "$WROTE" in *" $1 "*) return 0 ;; esac; return 1; }
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
  # tee -a, NOT tee: with the continuation below there can be several stops in one session, and an overwriting tee kept only the
  # last one - which loses the first cause, usually the one that matters.
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee -a "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"; fi
  mark_written "${ROWS[$STAGE]}"
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do
    written "${ROWS[$i]}" && continue
    resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the session stopped at $1"; mark_written "${ROWS[$i]}"
  done
  return 1; }
# A ROW THAT CANNOT MEASURE BECAUSE THE PRODUCT HAS NOT SPOKEN YET IS NOT A SESSION THAT ENDED. blocked() still ends the session:
# a missing dump, a dead device, an open that did not happen or a picker that did not land is every row's problem, not one row's.
# waiting() records the row as NO-SIGNAL with its `waiting on id=<id>` reason and returns 0, so the next row runs - and the next
# row establishes its own precondition from nothing (own alive check, own open with its content proof, own mark).
CONTINUED_FROM=""
waiting() { frame "waiting-${1}"; local why="$2"
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
  printf 'Waiting at %s (nosignal): %s\n' "$1" "$why" | tee -a "$OUT/stop.txt"
  # A ROW THAT WAITS AFTER AN EARLIER WAIT SAYS SO TOO: only the res emitters appended the note, so in run 49102343422 every row
  # in both ledgers waited and no cell could carry it. CONTINUED_FROM still holds the earlier stage here - it is replaced below.
  resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why$(cont_note)"
  mark_written "${ROWS[$STAGE]}"
  CONTINUED_FROM="$1"
  return 0; }
# A ROW THAT RUNS AFTER A WAITED ONE SAYS SO: without the note a later PASS reads as if the session ran straight through.
cont_note() { [ -z "$CONTINUED_FROM" ] || printf ' (continued past the block at %s)' "$CONTINUED_FROM"; }
blocked_all() { local why=$1 i
  frame "stopped-pre"; printf 'Stopped before the rows (nosignal): %s\n' "$why" | tee -a "$OUT/stop.txt"
  for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: $why"; done
  return 1; }
resn() { local r=MANUAL
  if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed && r=FAIL; fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }

PROBE_WHY=""
probe() { local name=$1 i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do i=$((i+1)); if _fresh_dump "$name"; then return 0; fi; PROBE_WHY="${_FRESH_DUMP_WHY:-no reason recorded}"; sleep 1; done
  return 1; }
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
control_tap() { local name=$1 label=$2 xy
  probe "$name" || return 2
  xy=$(python3 - "$OUT/$name.xml" "$label" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = (re.search(' text="([^"]*)"', n) or [None, ''])[1]
    d = (re.search('content-desc="([^"]*)"', n) or [None, ''])[1]
    if sys.argv[2] not in (t, d):
        continue
    b = (re.search('bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n) or None)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    print('%d %d' % ((x1 + x2) // 2, (y1 + y2) // 2)); raise SystemExit(0)
raise SystemExit(1)
PYC
)
  [ -n "$xy" ] || return 1
  adb shell input tap $xy; sleep 1.5; return 0
}
skipaf() { probe af 2>/dev/null || return 0; xml_has af 'Allow all files access' || return 0
  if control_tap afn 'NOT NOW'; then sleep 2; else adb shell input keyevent 4; sleep 2; fi
  probe af2 2>/dev/null || return 0
  xml_has af2 'Allow all files access' && { SKIPAF_WHY="the all-files dialog is still up after NOT NOW and Back"; return 1; }
  return 0; }
buffer_has() { # dump name, string : 0 when some node's text or content-desc holds the string
  python3 - "$OUT/$1.xml" "$2" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer('<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    for attr in (' text="', 'content-desc="'):
        i = n.find(attr)
        if i < 0:
            continue
        j = n.find('"', i + len(attr))
        if j > i and sys.argv[2] in n[i + len(attr):j]:
            raise SystemExit(0)
raise SystemExit(1)
PYC
}
open_by_name() { # file name, dump name : the app's own quick open, 0 when a dump came back
  # Ctrl+P IS THE QUICK OPEN (Go: Quick Open File, PalMode.FILES - MainActivity.kt:363, :2079). "Open File by Name" was never a
  # command: run 49099944682 typed it into the commands palette, nothing matched, the palette closed, and the filename landed in
  # the editor buffer (opened-big.xml holds text="big-105048.txt" in the CodeEditor node with the tab strip still "● untitled.txt").
  ctrl 44; sleep 2
  probe "pal-$2" || return 1
  type_text "$1"; sleep 1.5
  key enter; sleep 4
  probe "$2"
}

run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true; caption_audit' EXIT
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local TAG; TAG=$(date -u +%H%M%S)
  local BIG=$dir/big-$TAG.txt
  local CRLF=$dir/crlf-$TAG.txt
  { printf 'tag=%s\nbig=%s\ncrlf=%s\n' "$TAG" "$BIG" "$CRLF"; } > "$OUT/paths.txt"
  adb shell mkdir -p "$dir" >/dev/null
  # A 12 MB file of numbered lines, with the run's tag on the LAST line: big enough that a 2 MB cap must bite, and with a line far
  # past the first window that carries a string only this run could have written.
  adb shell "awk 'BEGIN{for(i=1;i<400000;i++) printf \"line %d %s\\n\", i, \"xxxxxxxxxxxxxxxxxxxxxxxx\"; printf \"SCROLL-$TAG\\n\"}' > '$BIG'" >/dev/null 2>&1
  # A CRLF file with a BOM: the round trip that keeps the text but not the bytes is exactly what a screen-based row cannot see.
  printf '\xef\xbb\xbfalpha-%s\r\nbeta\r\ngamma\r\n' "$TAG" > "$OUT/crlf.txt"
  adb push "$OUT/crlf.txt" "$CRLF" >/dev/null
  local BIG_SIZE; BIG_SIZE=$(dev_size "$BIG")
  { printf 'big_size=%s\ncrlf_sha=%s\n' "${BIG_SIZE:-unreadable}" "$(dev_sha "$CRLF")"; } >> "$OUT/paths.txt"
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift 43; sleep 3
  probe picker-open || { blocked_all "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked_all 'the tap on Documents did not land'; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { blocked_all 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked_all 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked_all "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked_all 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi

  # ---- BIG-CAP -------------------------------------------------------------------------------------------
  STAGE=0
  local SHA_BEFORE; SHA_BEFORE=$(dev_sha "$BIG")
  local MK; MK=$(mark_log)                 # the capture is cumulative; the window is taken before the open it judges
  open_by_name "big-$TAG.txt" opened-big || { blocked cap "no readable hierarchy after opening big-$TAG.txt: $PROBE_WHY"; return 1; }
  # THE OPEN IS PROVEN BEFORE THE EVENT IS MISSED: the file's first line is on screen or this row would report a missing event for
  # an open that never happened, which is the shape run 49099944682 had on the persist side.
  buffer_has opened-big "line 1 " || { blocked cap "the dump after Ctrl+P holds no editor text carrying the file's first line, so big-$TAG.txt did not open and a missing file.capped would not be this row's only reason (opened-big.xml)" ; return 1; }
  local CAPPED; CAPPED=$(ev_since "$MK" 'file.capped')
  { printf 'big_sha_before=%s\nfile_capped_line=%s\n' "${SHA_BEFORE:-unreadable}" "$(printf '%s' "$CAPPED" | cut -c1-160)"; } >> "$OUT/paths.txt"
  if [ -z "$CAPPED" ]; then
    waiting cap "waiting on id=file.capped - the app logged none for this open, so nothing on this build reports how many bytes of a large file it loaded or what cap it applied; the row cannot tell a capped preview from a view that never loaded (paths.txt logcat-full.txt)"
  else
    local C_LOADED C_CAP C_SIZE
    C_LOADED=$(ev_field "$CAPPED" loaded); C_CAP=$(ev_field "$CAPPED" cap); C_SIZE=$(ev_field "$CAPPED" size)
  [ -n "$C_LOADED" ] && [ -n "$C_CAP" ] && [ -n "$C_SIZE" ] || { blocked cap "the file.capped event does not carry loaded=, cap= and size= - all three are required, because without size= the cap cannot be checked against the file: $(printf '%s' "$CAPPED" | cut -c1-160)" fail; return 1; }
  # THE FIXTURE MUST BE ABLE TO FAIL THIS ROW: a file at or under the cap makes "loaded == cap" true whether the cap works or not.
  if [ -z "${BIG_SIZE:-}" ] || [ "${BIG_SIZE:-0}" -le "$C_CAP" ] 2>/dev/null; then
    blocked cap "the fixture is ${BIG_SIZE:-unreadable} bytes and the app's cap is $C_CAP, so the file does not exceed the cap and this row could pass without the cap doing anything (paths.txt) - a fixture fault, not a product finding"
    return 1
  fi
  [ "$C_LOADED" = "$C_CAP" ] || { blocked cap "the app loaded $C_LOADED bytes of a $C_SIZE byte file with a cap of $C_CAP, so the cap was not applied (paths.txt)" fail; return 1; }
  [ "$(dev_sha "$BIG")" = "${SHA_BEFORE:-x}" ] || { blocked cap "the file's bytes changed while it was only opened ($SHA_BEFORE -> $(dev_sha "$BIG")) (paths.txt)" fail; return 1; }
  res BIG-CAP "${FEAT['BIG-CAP']}" 1 "paths.txt (the app reported id=file.capped loaded=$C_LOADED cap=$C_CAP size=$C_SIZE for a ${BIG_SIZE}-byte fixture that exceeds the cap, and the file's hash is unchanged)$(cont_note)"
  fi

  # ---- BIG-SCROLL ----------------------------------------------------------------------------------------
  STAGE=1
  # THIS ROW ESTABLISHES ITS OWN PRECONDITION, because it can run after BIG-CAP waited on a missing event: its own alive check, its
  # own open with the content proof, its own mark. A row that read a window an earlier row established would measure that row.
  alive && ! crashed || { blocked scroll "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  open_by_name "big-$TAG.txt" opened-scroll || { blocked scroll "no readable hierarchy after opening big-$TAG.txt: $PROBE_WHY"; return 1; }
  buffer_has opened-scroll "line 1 " || { blocked scroll "the dump after Ctrl+P holds no editor text carrying the file's first line, so big-$TAG.txt did not open for this row (opened-scroll.xml)" ; return 1; }
  # GO TO A LINE FAR PAST THE WINDOW, and require the app's own window report to say the line is inside it: the pair is what separates
  # "did not scroll" from "scrolled and drew nothing".
  local MKS; MKS=$(mark_log)            # this row's own mark, after its own open: every file.window before it belongs to another row
  ctrl 34; sleep 1                      # Ctrl+G: go to line
  probe gotoline || { blocked scroll "no readable hierarchy after Ctrl+G: $PROBE_WHY"; return 1; }
  type_text "400000"; sleep 1; key enter; sleep 3
  probe scrolled || { blocked scroll "no readable hierarchy after the line number: $PROBE_WHY"; return 1; }
  local WINDOW WCOUNT; WINDOW=$(ev_last_since "$MKS" 'file.window'); WCOUNT=$(count_since "$MKS" 'file.window')
  { printf 'file_window_lines_seen=%s\nfile_window_line=%s\n' "${WCOUNT:-0}" "$(printf '%s' "$WINDOW" | cut -c1-160)"; } >> "$OUT/paths.txt"
  if [ -z "$WINDOW" ]; then
    waiting scroll "waiting on id=file.window - the app logged none for this scroll, so nothing on this build says which lines the view holds; a line of text on screen could be the first window or the four-hundred-thousandth (paths.txt)"
  else
    local W_FROM W_TO W_TOTAL; W_FROM=$(ev_field "$WINDOW" from); W_TO=$(ev_field "$WINDOW" to); W_TOTAL=$(ev_field "$WINDOW" total)
  # THE TOTAL IS WHAT MAKES "THE WINDOW COVERS LINE 400000" CHECKABLE: without it the row would assert a line number against a file it
  # never measured, and a fixture with fewer lines than the go-to-line target would pass on a window clamped to the end.
  [ -n "$W_TOTAL" ] || { blocked scroll "the file.window event does not carry total=, the file's line count, so the row cannot check that line 400000 exists in this fixture: $(printf '%s' "$WINDOW" | cut -c1-160)" fail; return 1; }
  case "$W_TOTAL" in ''|*[!0-9]*) blocked scroll "the file.window event carries a non-numeric total=, so the row cannot compare it to the go-to-line target: $(printf '%s' "$WINDOW" | cut -c1-160)" fail; return 1 ;; esac
  buffer_has scrolled "SCROLL-$TAG" || { blocked scroll "the dump after go-to-line holds no text carrying SCROLL-$TAG, so the far line was not drawn (scrolled.xml)" fail; return 1; }
  case "${W_FROM:-}" in ''|*[!0-9]*) blocked scroll "the file.window event does not carry a numeric from=: $(printf '%s' "$WINDOW" | cut -c1-160)" fail; return 1 ;; esac
  [ "${W_TOTAL:-0}" -ge 400000 ] || { blocked scroll "the app reports a file of $W_TOTAL lines, so line 400000 does not exist in it and this fixture cannot test a far line (paths.txt) - a fixture fault, not a product finding"; return 1; }
  [ "$W_FROM" -le 400000 ] && [ "${W_TO:-0}" -ge 400000 ] || { blocked scroll "the far line is on screen but the app's window says lines $W_FROM to $W_TO of $W_TOTAL, which do not contain 400000 (paths.txt)" fail; return 1; }
  res BIG-SCROLL "${FEAT['BIG-SCROLL']}" 1 "paths.txt scrolled.xml (the tag line SCROLL-$TAG is on screen and the app's window covers lines $W_FROM to $W_TO of $W_TOTAL)$(cont_note)"
  fi

  # ---- BIG-NO-EDIT ---------------------------------------------------------------------------------------
  STAGE=2
  # ITS OWN PRECONDITION AGAIN: this row can run after BIG-SCROLL waited, and it needs the capped file open and focused itself.
  alive && ! crashed || { blocked noedit "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  open_by_name "big-$TAG.txt" opened-noedit || { blocked noedit "no readable hierarchy after opening big-$TAG.txt: $PROBE_WHY"; return 1; }
  buffer_has opened-noedit "line 1 " || { blocked noedit "the dump after Ctrl+P holds no editor text carrying the file's first line, so big-$TAG.txt did not open for this row (opened-noedit.xml)" ; return 1; }
  local SHA_NOW; SHA_NOW=$(dev_sha "$BIG")
  local MKK; MKK=$(mark_log)             # the key proof is read only after the keystroke it judges, and matched by its own code
  type_text "z"; sleep 1
  probe afterkey || { blocked noedit "no readable hierarchy after the keystroke: $PROBE_WHY"; return 1; }
  # THE KEYSTROKE MUST BE PROVEN TO HAVE LANDED before a refusal or an unchanged hash means anything. The app logs every key inside
  # dispatchKeyEvent (MainActivity.kt:1950), so `input text z` does log a line - but a bare grep for any dpad-key line matched the
  # Ctrl+G and the 400000 of the row above in run 49099114414's review, so the match is the z's own code (54, ACTION_DOWN) inside
  # the window that starts at the mark.
  local KEY_LINE; KEY_LINE=$(grep_since "$MKK" 'dpad-key code=54 action=0')
  { printf 'key_line=%s\nbig_sha_before_edit=%s\n' "$(printf '%s' "$KEY_LINE" | cut -c1-160)" "${SHA_NOW:-unreadable}"; } >> "$OUT/paths.txt"
  [ -n "$KEY_LINE" ] || { blocked noedit "the window after the keystroke holds no dpad-key code=54 action=0 line, so this run cannot prove the z reached the app; an unchanged file would then prove nothing (paths.txt)"; return 1; }
  local RO; RO=$(ev_since "$MKK" 'file.readonly')
  if [ -z "$RO" ]; then
    waiting noedit "waiting on id=file.readonly - the z landed and the app logged no refusal, so nothing on this build says the edit was refused rather than silently dropped (paths.txt)"
  else
    [ "$(dev_sha "$BIG")" = "${SHA_NOW:-x}" ] || { blocked noedit "the capped file's bytes changed after a keystroke ($SHA_NOW -> $(dev_sha "$BIG")) (paths.txt)" fail; return 1; }
    res BIG-NO-EDIT "${FEAT['BIG-NO-EDIT']}" 1 "paths.txt (the app logged id=file.readonly after a keystroke it also logged as dpad-key, and the file's hash is unchanged at $SHA_NOW)$(cont_note)"
  fi

  # ---- ENC-ROUNDTRIP -------------------------------------------------------------------------------------
  STAGE=3
  alive && ! crashed || { blocked roundtrip "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  local CRLF_BEFORE; CRLF_BEFORE=$(dev_sha "$CRLF")
  open_by_name "crlf-$TAG.txt" opened-crlf || { blocked roundtrip "no readable hierarchy after opening crlf-$TAG.txt: $PROBE_WHY"; return 1; }
  buffer_has opened-crlf "alpha-$TAG" || { blocked roundtrip "the dump holds no text carrying alpha-$TAG, so the file did not open and the round trip is not measured (opened-crlf.xml)"; return 1; }
  local MKV; MKV=$(mark_log)
  ctrl 47; sleep 3                       # Ctrl+S: save
  local SAVED; SAVED=$(ev_since "$MKV" 'file.saved')
  { printf 'crlf_sha_before=%s\nfile_saved_line=%s\n' "${CRLF_BEFORE:-unreadable}" "$(printf '%s' "$SAVED" | cut -c1-160)"; } >> "$OUT/paths.txt"
  # NO SAVE AND A BYTE-EXACT SAVE BOTH LEAVE THE HASH UNCHANGED, so the save event is a required witness rather than a nicety.
  if [ -z "$SAVED" ]; then
    waiting roundtrip "waiting on id=file.saved - the app logged none after Ctrl+S, so this run cannot tell a byte-exact save from no save at all; the hash is unchanged either way (paths.txt)"
  else
    local S_BYTES; S_BYTES=$(ev_field "$SAVED" bytes)
    [ -n "$S_BYTES" ] || { blocked roundtrip "the save event does not carry bytes=, so a save that wrote nothing would look identical to one that wrote the file: $(printf '%s' "$SAVED" | cut -c1-160)" fail; return 1; }
    grep -q "crlf-$TAG.txt" <<<"$SAVED" || { blocked roundtrip "the save event does not name crlf-$TAG.txt: $(printf '%s' "$SAVED" | cut -c1-160)" fail; return 1; }
    [ "$(dev_sha "$CRLF")" = "${CRLF_BEFORE:-x}" ] || { blocked roundtrip "the CRLF+BOM file's bytes changed across an unchanged save ($CRLF_BEFORE -> $(dev_sha "$CRLF")), so the round trip is not byte-exact (paths.txt)" fail; return 1; }
    res ENC-ROUNDTRIP "${FEAT['ENC-ROUNDTRIP']}" 1 "paths.txt (the app logged id=file.saved naming crlf-$TAG.txt and writing $S_BYTES bytes, and the device sha256 is unchanged at $CRLF_BEFORE - BOM and CRLFs intact)$(cont_note)"
  fi

  # ---- ENC-REMOTE ----------------------------------------------------------------------------------------
  STAGE=4
  alive && ! crashed || { blocked remote "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  # THE SERVER IS THE RUNNER, AND THE ROW HASHES IT AS A LOCAL FILE. qa-multi.yml starts sshd on the runner and 10.0.2.2 is the
  # emulator's alias for its host, so an ssh from the runner to 10.0.2.2 reaches nothing (or, worse, another machine on the runner's
  # network) - the row would then hash a file the app never wrote. The tagged file is seeded on the runner here and hashed with sudo,
  # and the app reaches it from inside the emulator at 10.0.2.2, which is the direction that actually exists.
  local RF=/home/qa/crlf-$TAG.txt
  if [ ! -d /home/qa ]; then
    blocked remote "the runner has no /home/qa, so the SFTP fixture this row needs is not set up in this workflow - a precondition of the row, not a finding about the app"
    return 1
  fi
  printf '\xef\xbb\xbfalpha-%s\r\nbeta\r\ngamma\r\n' "$TAG" > "$OUT/remote-crlf.txt"
  sudo cp "$OUT/remote-crlf.txt" "$RF" 2>/dev/null && sudo chown qa:qa "$RF" 2>/dev/null || {
    blocked remote "the tagged fixture file $RF could not be seeded on the runner (sudo cp failed), so the remote round trip has no baseline - a precondition of the row"
    return 1
  }
  local RSHA_BEFORE; RSHA_BEFORE=$(sudo sha256sum "$RF" 2>/dev/null | awk '{print $1}')
  [ -n "${RSHA_BEFORE:-}" ] || { blocked remote "the seeded fixture $RF could not be hashed on the runner, so the comparison has no baseline (paths.txt)" ; return 1; }
  cshift 44; sleep 2; type_text "Terminal: SSH connect"; sleep 1; key enter; sleep 2
  type_text "qa@10.0.2.2"; sleep 1; key enter; sleep 8
  probe ssh-open || { blocked remote "no readable hierarchy after the SSH connect: $PROBE_WHY"; return 1; }
  local MKR; MKR=$(mark_log)
  open_by_name "crlf-$TAG.txt" opened-remote || { blocked remote "no readable hierarchy after opening the remote file: $PROBE_WHY"; return 1; }
  buffer_has opened-remote "alpha-$TAG" || { blocked remote "the dump holds no text carrying alpha-$TAG for the remote file, so it did not open (opened-remote.xml)" fail; return 1; }
  MKR=$(mark_log)                        # re-marked after the open: only a save that happens from here counts for this row
  ctrl 47; sleep 4
  local RSAVED; RSAVED=$(ev_since "$MKR" 'file.saved')
  { printf 'remote_sha_before=%s\nremote_save_line=%s\n' "$RSHA_BEFORE" "$(printf '%s' "$RSAVED" | cut -c1-160)"; } >> "$OUT/paths.txt"
  if [ -z "$RSAVED" ]; then
    waiting remote "waiting on id=file.saved - the app logged none for the remote save, so the comparison below would be between two states nobody changed (paths.txt)"
  else
    local R_BYTES; R_BYTES=$(ev_field "$RSAVED" bytes)
    [ -n "$R_BYTES" ] || { blocked remote "the remote save event does not carry bytes=, so a save that wrote nothing would look identical to one that wrote the file: $(printf '%s' "$RSAVED" | cut -c1-160)" fail; return 1; }
    # THE PATH HASHED ON THE SERVER MUST BE THE PATH THE APP SAYS IT WROTE, or a hash of the wrong file passes this row.
    # THE PATH MUST BE THE REMOTE ONE. A basename match also matches the device path ENC-ROUNDTRIP saved a moment ago, so an app that
    # saved locally would leave the runner's file unchanged and pass this row for the wrong reason - the same failure shape as no save.
    case "$RSAVED" in
      */sdcard/*) blocked remote "the remote save event names a device path, so the save never left the device and the runner's file this row hashes was not written: $(printf '%s' "$RSAVED" | cut -c1-160)" fail; return 1 ;;
    esac
    grep -qE "(/home/qa/crlf-$TAG\.txt|sftp://)" <<<"$RSAVED" || { blocked remote "the remote save event names neither /home/qa/crlf-$TAG.txt nor an sftp:// path, so the file hashed on the runner is not the file the app says it wrote: $(printf '%s' "$RSAVED" | cut -c1-160)" fail; return 1; }
    local RSHA_AFTER; RSHA_AFTER=$(sudo sha256sum "$RF" 2>/dev/null | awk '{print $1}')
    [ -n "${RSHA_AFTER:-}" ] || { blocked remote "the remote file could not be hashed after the save, so nothing here can be compared (paths.txt)" ; return 1; }
    [ "$RSHA_AFTER" = "$RSHA_BEFORE" ] || { blocked remote "the server-side bytes changed across an unchanged save ($RSHA_BEFORE -> $RSHA_AFTER) (paths.txt)" fail; return 1; }
    res ENC-REMOTE "${FEAT['ENC-REMOTE']}" 1 "paths.txt (the app logged id=file.saved naming crlf-$TAG.txt and writing $R_BYTES bytes, and the sha256 of $RF on the runner is unchanged at $RSHA_BEFORE)$(cont_note)"
  fi
  return 0
}
run_flow
# THE SCRIPT GATES ITSELF, AND A ROW THAT COULD NOT MEASURE IS NOT A FAILED RUN. Every blocked row returns 1 from run_flow, so this
# script used to exit 1 on any NO-SIGNAL and paint the job red with a clean ledger - run 49099944682 failed at this step with
# BIG-CAP waiting on id=file.capped and no FAIL row anywhere. NO-SIGNAL is counted and printed and does not fail the run; only a
# FAIL row does. Exit 3 stays reserved for the lib check at the top.
PASSN=$(grep -c '| PASS |' "$OUT/results.md" || true)
FAILN=$(grep -c '| FAIL |' "$OUT/results.md" || true)
NOSIGNN=$(grep -c '| NO-SIGNAL: ' "$OUT/results.md" || true)
MANN=$(grep -c '| MANUAL |' "$OUT/results.md" || true)
echo "rows: $PASSN PASS, $FAILN FAIL, $NOSIGNN NO-SIGNAL, $MANN MANUAL (a NO-SIGNAL row carries MANUAL in its Result cell and its waiting reason in the evidence, so the last two counts overlap)"
[ "$FAILN" -gt 0 ] && exit 1
exit 0
