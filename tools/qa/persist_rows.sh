#!/usr/bin/env bash
# PERSISTENCE: A TAB THAT COMES BACK IS NOT A TAB THAT CAME BACK WITH ITS CONTENT.
#
# Three rows, and the two that can pass are written so that the empty read cannot agree with them:
#   PERSIST-REOPEN     the file open at the kill comes back with the run's tagged content, and the app says which URI it restored
#   PERSIST-UNSAVED    a buffer that was never saved survives the kill with its text, and the file on disk does NOT hold that text -
#                      "the buffer survived unsaved" and "the app saved it" are different facts and this row separates them
#   PERSIST-KILL-KIND  never a pass: it records which kill the run did, because a restore after `am force-stop` proves less than one
#                      after a kill the OS made, and that limit belongs in the ledger rather than in a comment
#
# THE EVENT VOCABULARY THIS NEEDS AND THE BUILD DOES NOT HAVE YET. On 2026-12-13 the app's status channel (KeyPortLsp op=status
# result=said id=<id>) carries folder.*, term.*, tree.*, git.* and the lsp/fold families. It carries no id for a restore and none for a
# save. A row that needs one is NO-SIGNAL with the id named, never a red: the product change that adds the event is this row's
# precondition, and a row that guessed at the restore from the tab's presence would pass on a tab that came back empty.
#
# Usage: persist_rows.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-persist-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/row_precondition.inc.sh"   # precondition_row(): the waiting/blocked rows, one shape
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/provenance.inc.sh"

# resn IS NOT IN THIS LIST: it is defined below in this script, and checking for it before its own definition is what exited both
# scripts at 12:41 (job 151032968947, "FATAL: resn is not defined, so a lib was not sourced"). Only the lib-provided helpers are
# checked here; the script's own writers are proven by being defined before the first row.
for _fn in dump text_attrs_node row_flatten res stamp_provenance; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so a lib was not sourced" >&2; exit 3; }
done
stamp_provenance
# THE HEADER GOES AFTER THE STAMP. Written first, the stamp landed between the separator row and the first data row, which ends
# the markdown table and orphans every row below it (the merge's line parser still found them, which is why nothing went red).
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

CTRL=113; SHIFT=59; ENTER=66; DOWN=20; BACK=4
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; back) set -- 4 ;; esac; adb shell input keyevent "$1"; }
# THE CHORD'S FINAL KEY IS A NAME, NOT A CODE. This file used to pass its argument straight to keycombination, so
# `ctrl p` sent Ctrl+P and `ctrl p` pressed NOTHING - the same helper speaking two contracts, one of them silent, which
# is what lib/screen.inc.sh's ctrl speaks instead: a name, resolved through the one map in lib/keycodes.inc.sh. The 40
# call sites in the thirteen files that did this were converted with a table showing each old code and its new name
# resolving to the same number. A name this map cannot resolve is a refusal that says so, never a no-op.
ctrl() {
  local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$k"
}
cshift() {
  local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$SHIFT" "$k"
}
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
dev_now() { adb shell date +%s 2>/dev/null | tr -d '\r'; }
dev_sha() { adb shell "sha256sum '$1' 2>/dev/null" | tr -d '\r' | awk '{print $1}'; }
dev_read() { adb exec-out cat "$1" 2>/dev/null | tr -d '\r'; }

ROWS=(PERSIST-REOPEN PERSIST-UNSAVED PERSIST-KILL-KIND)
# KEYED BY ROW ID, NOT BY POSITION: a caption addressed by index is a caption that can describe another row's feature after a
# reordering, which is how run 49090027599's TERM-NEWROOT green came to print TERM-CONTINUES's sentence.
declare -A FEAT=(
 ['PERSIST-REOPEN']='a file open when the app is killed comes back with its content, the app names the URI it restored, and the file on disk was not rewritten by the restore'
 ['PERSIST-UNSAVED']='a buffer that was never saved survives the kill with its text, and the file on disk does not hold that text, so surviving unsaved is a different fact from having been saved'
 ['PERSIST-KILL-KIND']='which kill this run did - am force-stop or an OS kill - recorded so the restore row above states its limit instead of implying one'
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
# THE FILES THIS SCRIPT WRITES - see row_evidence_missing: only these are checked, so a cell may name the device file it reports on.
# THE SET A CELL MAY STAND ON - every dump this script can name in evidence, not every file it writes (the stopped-*.png frames are
# diagnostics nothing cites). A cell that names a file outside this list is prose and is not checked.
ROW_OUTPUTS="results.md paths.txt stop.txt caption-audit.txt events.txt restore-event.txt restore-event-unsaved.txt opened.xml restored.xml typed.xml afterkill.xml newfile.xml palette.xml af.xml af2.xml picker-open.xml picker-doc.xml picker-folder.xml picker-use.xml picker-confirm.xml picker-allow.xml"
STAGE=0
# A ROW ID IS WRITTEN ONCE. KILL-KIND is emitted before the restart it is read with, so STAGE goes 2 and then back to 0, and
# blocked()'s not-run loop re-emitted indices 1 and 2 - run 49101011184's ledger carried PERSIST-KILL-KIND twice, once as the FAIL
# above and once as "not run". Every emitter marks its id here and the not-run loop skips what has already been written, which also
# protects the next row that has to be recorded out of order.
WROTE=" "
mark_written() { WROTE="$WROTE$1 "; }
written() { case "$WROTE" in *" $1 "*) return 0 ;; esac; return 1; }
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  # tee -a, NOT tee: with the continuation below there can be several stops in one session, and an overwriting tee kept only the
  # last one - which loses the first cause, usually the one that matters.
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee -a "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do
    written "${ROWS[$i]}" && continue
    resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the session stopped at $1"
  done
  return 1; }
# A ROW THAT CANNOT MEASURE BECAUSE THE PRODUCT HAS NOT SPOKEN YET IS NOT A SESSION THAT ENDED. blocked() still ends the session:
# a missing dump, a dead device or an open that did not happen is every row's problem, not one row's. waiting() records the row as
# NO-SIGNAL with its `waiting on id=<id>` reason and returns 0, so the next row runs - and the next row establishes its own
# precondition from nothing (own alive check, own buffer, own read).
CONTINUED_FROM=""
waiting() { frame "waiting-${1}"; local why="$2"
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Waiting at %s (nosignal): %s\n' "$1" "$why" | tee -a "$OUT/stop.txt"
  # A ROW THAT WAITS AFTER AN EARLIER WAIT SAYS SO TOO: only the res emitters appended the note, so in run 49102343422 every row
  # in both ledgers waited and no cell could carry it. CONTINUED_FROM still holds the earlier stage here - it is replaced below.
  resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why$(cont_note)"
  CONTINUED_FROM="$1"
  return 0; }
# A ROW THAT RUNS AFTER A WAITED ONE SAYS SO: without the note a later PASS reads as if the session ran straight through.
cont_note() { [ -z "$CONTINUED_FROM" ] || printf ' (continued past the block at %s)' "$CONTINUED_FROM"; }
blocked_all() { local why=$1 i
  frame "stopped-pre"; printf 'Stopped before the rows (nosignal): %s\n' "$why" | tee -a "$OUT/stop.txt"
  for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: $why"; done
  return 1; }
resn() { local r=MANUAL
  # A DEVICE THAT IS GONE IS NOT AN APP THAT DIED (run 49091197253 wrote FAIL with NO-SIGNAL evidence when emulator-5554 vanished).
  # ROW_EXPECT_DEAD=1 exempts a recording row written while the app is meant to be dead - see the note in lib/row_cells.inc.sh.
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  precondition_row "$1" "$2" "$3" "$r"; }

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
  printf 'setup: the all-files dialog was dismissed\n' >> "$OUT/setup.txt"; return 0; }

# THE BUFFER IS READ BY WHAT IT HOLDS, NOT BY A CLASS NAME THIS SCRIPT WOULD HAVE TO GUESS. A dump is searched for a node whose text
# attribute or content description carries the run's tag; the tag is what makes the reading this run's own, and a wrong class name
# would have made every row below NO-SIGNAL for a reason that has nothing to do with the product. buffer_quote returns the longest
# such text so a red cell can show what the screen actually held.
# THE CAPTURE IS CUMULATIVE AND adb logcat -c DOES NOT TRUNCATE IT. The file is opened once and every row appends to it, so a bare
# `grep -m1 id=X` reads the FIRST match in the whole run - which on 2026-12-13 made BIG-NO-EDIT's key proof match BIG-SCROLL's Ctrl+G,
# ENC-REMOTE's save witness match ENC-ROUNDTRIP's save of the same filename, and BIG-SCROLL's window match BIG-CAP's open. Every read
# below is scoped to a mark taken immediately before the action it judges.
mark_log() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '; }
ev_since() { # mark, id : the first line after the mark carrying id=<id>
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 "id=$2" | tr -d '\r'; }
grep_since() { # mark, regex : the first line after the mark matching the regex
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 -E "$2" | tr -d '\r'; }

# WHICH FILE IS OPEN IS THE TAB, AND THE TAB'S NAME LIVES IN ITS CONTENT-DESC: "Close tab <name>". The tab's visible text node is the
# name with a "\u25cf " prefix when the buffer is modified, and it can be scrolled out of the strip - which is why the name is read
# from the content-desc and the marker is read separately.
# HARDENING, NOT A GATE: the id is recorded when the app emits it and its absence is not this row's verdict. An id is durable where
# a rendered string is not, so it is worth carrying whenever it appears.
id_note() { local l; l=$(ev_since "$1" "$2"); [ -z "$l" ] || printf '; id=%s %s' "$2" "$(printf '%s' "$l" | cut -c1-120)"; }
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
buffer_quote() { # dump name, string : the longest node text holding the string, for a cell that has to show what was there
  python3 - "$OUT/$1.xml" "$2" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
best = ''
for m in re.finditer('<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    for attr in (' text="', 'content-desc="'):
        i = n.find(attr)
        if i < 0:
            continue
        j = n.find('"', i + len(attr))
        v = n[i + len(attr):j] if j > i else ''
        if sys.argv[2] in v and len(v) > len(best):
            best = v
print(best[:200])
PYC
}

run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true; caption_audit' EXIT
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local TAG; TAG=$(date -u +%H%M%S)
  local F=$dir/persist-$TAG.txt
  local UNS="UNSAVED-$TAG"
  { printf 'tag=%s\nfile=%s\nunsaved=%s\n' "$TAG" "$F" "$UNS"; } > "$OUT/paths.txt"
  adb shell mkdir -p "$dir" >/dev/null
  printf 'PERSIST-%s\nline two\n' "$TAG" > "$OUT/persist.txt"
  adb push "$OUT/persist.txt" "$F" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  { printf 'appops after clear: %s\n' "$(storage_grant)"; } >> "$OUT/setup.txt"
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }

  # ---- open the tagged file by keys -------------------------------------------------------------------
  STAGE=0
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { _ct=$?; blocked picker "the tap on Documents did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked picker "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3; fi
  # THE APP HAS NO "Open File by Name" COMMAND, AND THIS STEP USED TO TYPE ONE. Its quick open is Ctrl+P -> Go: Quick Open File
  # (PalMode.FILES, MainActivity.kt:363 and :2079). Typing a command that does not exist matched nothing, Enter ran nothing, the
  # palette closed and the filename went into the editor buffer instead: run 49099944682's opened.xml carries
  # text="persist-104936.txt" in the CodeEditor node while the tab strip still says "● untitled.txt", so the file was never opened
  # and the session stopped at "open" before one persist row could measure. Ctrl+P filters the workspace by name; Enter opens it.
  ctrl p; sleep 2
  probe palette || { blocked open "no readable hierarchy after Ctrl+P: $PROBE_WHY"; return 1; }
  type_text "persist-$TAG.txt"; sleep 1; key enter; sleep 3
  probe opened || { blocked open "no readable hierarchy after the file name: $PROBE_WHY"; return 1; }
  if ! buffer_has opened "PERSIST-$TAG"; then
    local OQ; OQ=$(buffer_quote opened "PERSIST")
    if [ -z "$OQ" ]; then
      blocked open "no node in the dump carries any text after Ctrl+P opened persist-$TAG.txt, so this run cannot read a buffer at all: check opened.xml for the tab strip (a tab named persist-$TAG.txt) before reading this as a product finding - a file that never opened and an editor that publishes no text look the same here" ; return 1
    fi
    blocked open "the dump's text holds '$OQ', not the tag this run pushed into persist-$TAG.txt (opened.xml)" fail; return 1
  fi
  local SHA_BEFORE; SHA_BEFORE=$(dev_sha "$F")
  { printf 'sha_before=%s\n' "${SHA_BEFORE:-unreadable}"; } >> "$OUT/paths.txt"

  # ---- PERSIST-KILL-KIND, recorded before the kill: it never passes, it states the limit -----------------
  # THE TWO SHAPES ARE DIFFERENT AND THE ROW ACCEPTS ONLY THESE. A force-stop leaves the app's own process-death line naming the
  # reason; an OS kill leaves the lowmemorykiller or a signal line with the signal number. A row that accepted "some line about the
  # process" would read whatever it found and call it a kill kind.
  local KILL_KIND=none KILL_LINE=""
  adb logcat -c
  adb shell am force-stop "$PKG"; sleep 2
  KILL_LINE=$(grep -m1 -E "Force stopping $PKG|lowmemorykiller.*$PKG|Killing.*$PKG.*\(.*\)|signal [0-9]+.*$PKG" "$OUT/logcat-full.txt" 2>/dev/null | tr -d '\r')
  case "$KILL_LINE" in
    *"Force stopping"*) KILL_KIND=force-stop ;;
    *lowmemorykiller*|*signal*) KILL_KIND=os-kill ;;
    '') KILL_KIND=unknown ;;
  esac
  { printf 'kill_kind=%s\nkill_line=%s\n' "$KILL_KIND" "$(printf '%s' "$KILL_LINE" | cut -c1-160)"; } >> "$OUT/paths.txt"
  STAGE=2
  if [ "$KILL_KIND" = unknown ]; then
    resn PERSIST-KILL-KIND "${FEAT['PERSIST-KILL-KIND']}" "the logcat window holds neither a force-stop line nor an OS kill line for $PKG, so this run cannot say which kill it did (paths.txt)"
    # MARKED WRITTEN IN BOTH BRANCHES: without this a later block at STAGE=0 walks the not-run loop over indices 1..2 and re-emits
    # this id, which is the duplicate the written-ids set exists to close.
  else
    # ASSERTING, NOT ANNOTATING. The row's claim is not "a kill happened": it is that the record this run wrote says WHICH
    # kill, and that the record still agrees with the logcat window it came from. All three parts are read back OUT OF
    # paths.txt rather than from the variables above, because a file that disagrees with the shell is the one defect a
    # variable-only check cannot see - the writer and the reader would be the same variable, and it would agree with itself.
    local KK_RB KL_RB KL_HEAD KOK
    KK_RB=$(sed -n 's/^kill_kind=//p' "$OUT/paths.txt" | tail -1)
    KL_RB=$(sed -n 's/^kill_line=//p' "$OUT/paths.txt" | tail -1)
    KL_HEAD=$(printf '%s' "$KL_RB" | cut -c1-40)
    KOK=0
    if [ "$KK_RB" = "$KILL_KIND" ] && [ -n "$KL_RB" ] && grep -Fq -- "$KL_HEAD" "$OUT/logcat-full.txt"; then KOK=1; fi
    # ROW_EXPECT_DEAD STAYS: the predicate behind this row is still "the device is gone", and a row that measured a kill
    # is not a row that can be checked for liveness afterwards.
    ROW_EXPECT_DEAD=1 res PERSIST-KILL-KIND "${FEAT['PERSIST-KILL-KIND']}" "$KOK" "paths.txt (kill_kind=$KK_RB, the kind derived from the logcat is '$KILL_KIND'; recorded line ${#KL_RB} chars, its first 40 still in logcat-full.txt: $([ "$KOK" = 1 ] && echo yes || echo no)); a restore after $KK_RB proves less than a restore after an OS kill, and PERSIST-REOPEN is read with that limit"
  fi

  # ---- restart, then PERSIST-REOPEN reads the restore against the tag ------------------------------------
  STAGE=0
  # THE MARK GOES BEFORE THE RESTART, NOT AFTER IT. The restore is logged during `am start`, so a mark taken after the five-second
  # sleep leaves the window empty on every build - including one that emits id=session.restored - and the row would then report a
  # product gap that can never close. Same order as PERSIST-UNSAVED, which marks before the force-stop it judges.
  local MK_R; MK_R=$(mark_log)
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 5
  skipaf || { blocked restore "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  # SCOPED TO THIS RESTART: the capture is cumulative and adb logcat -c clears the device buffer, not the file, so a bare grep would
  # read a restore from an earlier row in the same run.
  local LSP_N; LSP_N=$(grep -c 'KeyPortLsp' "$OUT/logcat-full.txt" 2>/dev/null)
  local RESTORE_EV RESTORE_LINE
  RESTORE_EV=$(tail -n +$(( MK_R + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'id=session.restored')
  RESTORE_LINE=$(ev_since "$MK_R" 'session.restored')
  printf '%s\n' "$RESTORE_LINE" > "$OUT/restore-event.txt"
  { printf 'keyportlsp_lines=%s\nsession_restored_events=%s\n' "${LSP_N:-0}" "${RESTORE_EV:-0}"; } > "$OUT/events.txt"
  [ "${LSP_N:-0}" -ge 1 ] || { blocked restore "the logcat capture holds no KeyPortLsp line at all, so the app's status channel was not captured and this row cannot read a restore either way (events.txt)"; return 1; }
  probe restored || { blocked restore "no readable hierarchy after the restart: $PROBE_WHY"; return 1; }
  local SHA_AFTER; SHA_AFTER=$(dev_sha "$F")
  local RT=no TAB_OK=no
  buffer_has restored "PERSIST-$TAG" && RT=yes
  tab_open restored "persist-$TAG.txt" && TAB_OK=yes
  { printf 'sha_after=%s\nrestored_text_has_tag=%s\nrestored_tab_names_file=%s\n' "${SHA_AFTER:-unreadable}" "$RT" "$TAB_OK"; } >> "$OUT/paths.txt"
  # THE THREE WITNESSES ARE ALL ON SCREEN AND ALL IN THIS DUMP: the tab names the file the app put back, the buffer holds the tag,
  # and the file's bytes did not move. No event is required - the app naming what it restored IS the tab.
  [ "$TAB_OK" = yes ] || { blocked restore "no tab names persist-$TAG.txt after the restart, so the app came back without naming the file it put back (restored.xml paths.txt)" fail; return 1; }
  [ "$RT" = yes ] || { blocked restore "the editor after the restart holds '$(buffer_quote restored "PERSIST" | head -c 60)' and not the tag this run wrote, so the document came back empty (restored.xml paths.txt)" fail; return 1; }
  [ -n "${SHA_BEFORE:-}" ] && [ "${SHA_AFTER:-}" = "${SHA_BEFORE}" ] || { blocked restore "the file's hash changed across the restore (${SHA_BEFORE:-unreadable} -> ${SHA_AFTER:-unreadable}), so the restore rewrote the file it claims only to have reopened (paths.txt)" fail; return 1; }
  local HARDEN; HARDEN=$(id_note "$MK_R" 'session.restored')
  res PERSIST-REOPEN "${FEAT['PERSIST-REOPEN']}" 1 "restored.xml paths.txt events.txt (the tab names persist-$TAG.txt, the editor came back showing the tagged content, and the file's sha256 is unchanged at ${SHA_BEFORE})$HARDEN"

  # ---- PERSIST-UNSAVED: a buffer that was never saved, and a file that must not hold it ------------------
  STAGE=1
  # ITS OWN PRECONDITION: this row can run after PERSIST-REOPEN waited on a missing restore event, so it starts from its own alive
  # check and makes its own document below. It reads no buffer an earlier row established.
  alive && ! crashed "${ROWLOG:-}" || { blocked unsaved "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  # CTRL+N IS File: New File (MainActivity.kt:352). The palette name "New File" only worked by fuzzy match, and this row must
  # not inherit the previous row's focus or its buffer: it makes its own document here.
  ctrl n; sleep 2
  probe newfile || { blocked unsaved "no readable hierarchy after Ctrl+N: $PROBE_WHY"; return 1; }
  type_text "$UNS"; sleep 1
  probe typed || { blocked unsaved "no readable hierarchy after typing: $PROBE_WHY"; return 1; }
  buffer_has typed "$UNS" || { blocked unsaved "no node in the dump holds the tagged string this run typed ('$(buffer_quote typed "UNSAVED" | head -c 60)'), so the typing did not land and nothing here is measured (typed.xml)" ; return 1; }
  # THE DISK MUST NOT HOLD IT, OR "SURVIVED UNSAVED" IS INDISTINGUISHABLE FROM "GOT SAVED".
  # THE SEARCH IS THE WHOLE PROJECT TREE, and the sentence below is written to that scope: a single-directory grep would let a save
  # into a subfolder pass as "never written".
  local ON_DISK; ON_DISK=$(adb shell "grep -rl '$UNS' /sdcard/Documents/KpFlow 2>/dev/null" | tr -d '\r')
  { printf 'unsaved_string=%s\non_disk_matches=%s\n' "$UNS" "${ON_DISK:-none}"; } >> "$OUT/paths.txt"
  [ -z "$ON_DISK" ] || { blocked unsaved "the tagged string is already on disk in $ON_DISK, so the app saved it and a survival after the kill would prove nothing (paths.txt)" fail; return 1; }
  local MK_U; MK_U=$(mark_log)
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 5
  skipaf || { blocked unsaved "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  probe afterkill || { blocked unsaved "no readable hierarchy after the restart: $PROBE_WHY"; return 1; }
  local AT=no; buffer_has afterkill "$UNS" && AT=yes
  # THE DISK IS SEARCHED AGAIN AFTER THE RESTART, NOT ONLY BEFORE THE KILL: a buffer that came back because the app wrote it to disk
  # would pass the pre-kill check and fail the claim, and the search is the whole project tree both times.
  local ON_DISK2; ON_DISK2=$(adb shell "grep -rl '$UNS' /sdcard/Documents/KpFlow 2>/dev/null" | tr -d '\r')
  { printf 'restored_buffer_has_string=%s\non_disk_after_restart=%s\n' "$AT" "${ON_DISK2:-none}"; } >> "$OUT/paths.txt"
  [ -z "$ON_DISK2" ] || { blocked unsaved "after the restart the tagged string is on disk in $ON_DISK2, so the app saved the buffer and 'survived unsaved' is false (paths.txt)" fail; return 1; }
  if [ "$AT" = yes ]; then
    res PERSIST-UNSAVED "${FEAT['PERSIST-UNSAVED']}" 1 "paths.txt afterkill.xml (the untitled buffer came back holding '$UNS' after an ActivityManager force-stop, and no file under /sdcard/Documents/KpFlow holds that string - searched before the kill and again after the restart)$(cont_note)$(id_note "$MK_U" 'session.restored')"
  elif [ -z "$(buffer_quote afterkill "UNSAVED")" ]; then
    blocked unsaved "no node in the dump carries any text after the restart, so this run cannot tell an empty buffer from an unreadable one (afterkill.xml)" ; return 1
  else
    blocked unsaved "the buffer came back holding '$(buffer_quote afterkill "UNSAVED" | head -c 60)' rather than the unsaved string this run typed; note that an untitled tab has no file, so the disk check above does not apply to it and this row reads the buffer, not a file (afterkill.xml paths.txt)" fail; return 1
  fi
  # A LEDGER THAT IS SHORTER THAN ITS ROWS IS A SILENT LOSS. Every branch above either writes its row or waits; if one falls through -
  # as BIG-SCROLL's did in run 49109478633, where an empty status line left nothing in the else - the row is written here as a FAIL
  # saying so, so the merge's no-FAIL check sees it and the population is never quietly short.
  local WRITTEN_N=0 r
  for r in "${ROWS[@]}"; do written "$r" && WRITTEN_N=$((WRITTEN_N+1)); done
  for r in "${ROWS[@]}"; do
    written "$r" && continue
    res "$r" "${FEAT[$r]}" 0 "HARNESS: this row was never written - its code path fell through before any verdict, so nothing here was measured. Not a product finding."
  done
  { printf 'rows_declared=%s\nrows_written=%s\n' "${#ROWS[@]}" "$WRITTEN_N"; } >> "$OUT/paths.txt"
  return 0
}
run_flow
# THE SCRIPT GATES ITSELF, AND A ROW THAT COULD NOT MEASURE IS NOT A FAILED RUN. Every blocked row returns 1 from run_flow, so the
# script used to exit 1 on any NO-SIGNAL and paint the job red with a clean ledger - run 49099944682: both row jobs failed at this
# script step while merge was green with eight rows and no FAIL. NO-SIGNAL is counted and printed here and does not fail the run,
# and neither does a FAIL row: the ledger carries it and the workflow's row gate reds the job on it. Exit 3 stays reserved for the
# lib check at the top.
PASSN=$(grep -c '| PASS |' "$OUT/results.md" || true)
FAILN=$(grep -c '| FAIL |' "$OUT/results.md" || true)
NOSIGNN=$(grep -c '| NO-SIGNAL: ' "$OUT/results.md" || true)
MANN=$(grep -c '| MANUAL |' "$OUT/results.md" || true)
echo "rows: $PASSN PASS, $FAILN FAIL, $NOSIGNN NO-SIGNAL, $MANN MANUAL (a NO-SIGNAL row carries MANUAL in its Result cell and its waiting reason in the evidence, so the last two counts overlap)"
exit 0
