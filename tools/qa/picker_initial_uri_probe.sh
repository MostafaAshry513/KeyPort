#!/usr/bin/env bash
# HARNESS PROBE, NOT A PRODUCT ROW: can Android's own folder picker be opened INSIDE a folder we name, and can a keyboard
# then finish the selection there?
#
# WHY. Run 49065932247 measured, with its own control, that injected keys do reach the folder picker (Enter on the button
# the picker reported as focused opened that button's New folder dialog) and that three kinds of key, 24 presses each,
# never moved focus onto a folder tile. If the picker's folder list cannot be entered by keys, a keyboard-only open
# cannot go through it - unless the picker is opened at the folder itself, where the only thing left to reach is its own
# USE THIS FOLDER button, which is a Button like the one the keys did reach.
#
# This probe answers that on the platform alone, before any product code changes: launch the picker with
# DocumentsContract.EXTRA_INITIAL_URI pointing at the fixture folder, then read whether it opened there, whether a TAB pass
# reaches USE THIS FOLDER, and whether Enter on it finishes the picker. Nothing here is a KeyPort claim.
#
# Usage: picker_initial_uri_probe.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-picker-uri-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$HERE/lib/ready.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
CTRL=113; SHIFT=59; TAB=61; ENTER=66; BACK=4
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/anr.inc.sh"      # crashed(): row_cells.inc.sh calls it, and the note below claims this lib is in scope
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
. "$HERE/lib/dump.inc.sh"     # dump_to(): what screen.inc.sh reads through
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
key() { adb shell input keyevent "$1"; }
alive() { true; }                       # the subject here is the system picker, not the app under test
# NO LOCAL crashed(). It was a stub returning 1 - a local copy of a shared predicate that always said "the app did not crash" and shadowed the one reader in lib/anr.inc.sh, which is the drift anr_reader_check.py exists to find. Nothing in this probe called it; the lib is sourced above, so the shared definition is the only one in scope.
tapt() { return 1; }
# resn IS NOT DEFINED HERE. lib/rows.inc.sh provides it, and it does what this body did and one thing more: it
# writes the app's state at the row's end and any crash in the row's window into the evidence, which is the reading
# this body left to the reader to infer. The verdict is unchanged - this file's rows were MANUAL on every path and
# stay MANUAL - and the only difference on the four paths is that clause.

PROBE_ATTEMPTS=0; PROBE_WHY=""
probe_dump() { # $1 = dump name : 0 with a certified dump, 1 with PROBE_WHY naming what the attempt hit
  # THE REASON IS THE TREE'S OWN DUMP'S, WORD FOR WORD. This file carried its own three-attempt loop and then one bare
  # `uiautomator dump --compressed`, and when uiautomator printed nothing its whole diagnosis was "(exit 137): " with
  # nothing after the colon - the sentence that sent two lanes to a picker that was on screen and correct on 2026-12-25.
  # lib/dump.inc.sh already retries, asks for --compressed once when the plain dump comes back empty, and names the exit
  # status, the elapsed seconds, the attempt and whether the command said anything at all. So this asks it, and keeps
  # the two names its callers read: PROBE_WHY for the sentence, and the return code for the branch.
  PROBE_WHY=""
  if dump_to "$1"; then return 0; fi
  PROBE_WHY="$(dump_reason)"
  return 1
}
node_read() { # dump : prints "focused-class<TAB>focused-label<TAB>use-folder-enabled<TAB>breadcrumb" for the reader's own use
  python3 - "$OUT/$1.xml" <<'PY'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
fcls = flabel = use = ''
labels = []
for m in re.finditer(NODE, x):
    n = m.group(0)
    g = lambda a: (re.search(' ' + a + '="([^"]*)"', n) or [None, ''])[1]
    label = g('text') or g('content-desc')
    if label:
        labels.append(label)
    if g('focused') == 'true' and not fcls:
        fcls, flabel = g('class').split('.')[-1], label
    if label == 'USE THIS FOLDER':
        use = g('enabled')
print('%s\t%s\t%s\t%s' % (fcls, flabel, use, ' | '.join(labels[:8])))
PY
}
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
run_probe() {
  adb wait-for-device
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  adb shell mkdir -p /sdcard/Documents/KpFlow >/dev/null
  printf 'value = 1\n' > "$OUT/initial.txt"; adb push "$OUT/initial.txt" /sdcard/Documents/KpFlow/flow.py >/dev/null
  # A FIXTURE CREATED BY adb IS NOT IN THE MEDIA INDEX, and a picker that lists Recent will not show it. This probe opens
  # the tree by EXTRA_INITIAL_URI, and the externalstorage provider lists the directory rather than the index, so its
  # assertion does not depend on this line - but the same fixture setup in a row that reads Recent would measure the
  # harness instead of the app, so the scan is here rather than left to the next person to remember. The scan is one line
  # per file because MEDIA_SCANNER_SCAN_FILE takes one URI.
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/KpFlow/flow.py >/dev/null 2>&1
  local uri='content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FKpFlow'
  key $BACK; sleep 1
  adb shell am start -a android.intent.action.OPEN_DOCUMENT_TREE --eu android.provider.extra.INITIAL_URI "$uri" > "$OUT/am-start.txt" 2>&1
  sleep 4
  probe_dump uri-open || { resn PICKER-URI-OPEN 'the picker opens at a folder named by EXTRA_INITIAL_URI' "no readable hierarchy after the launch: $PROBE_WHY"; resn PICKER-URI-USE 'a TAB pass reaches USE THIS FOLDER on that screen' 'not run: no readable screen'; resn PICKER-URI-ENTER 'Enter on USE THIS FOLDER finishes the picker' 'not run: no readable screen'; return 1; }
  fgsnap focus | grep -E 'mCurrentFocus' | tr -d '\r' > "$OUT/uri-open.window.txt"
  IFS=$'\t' read -r FCLS FLABEL USE ENAB LABELS < <(node_read uri-open)
  printf 'focus=%s/%s use=%s labels=%s\n' "${FCLS:-none}" "${FLABEL:-none}" "${USE:-none}" "${LABELS:-none}" > "$OUT/uri-open.reading.txt"
  if xml_has uri-open 'KpFlow' && [ "${USE:-}" = true ]; then
    res PICKER-URI-OPEN "the picker opened inside the folder named by EXTRA_INITIAL_URI and its USE THIS FOLDER is enabled (focus ${FCLS:-none}/${FLABEL:-none})" 1 "uri-open.xml uri-open.reading.txt uri-open.window.txt am-start.txt"
  else
    resn PICKER-URI-OPEN 'the picker opens at a folder named by EXTRA_INITIAL_URI' "the screen does not show the fixture folder with an enabled USE THIS FOLDER (focus ${FCLS:-none}/${FLABEL:-none}, USE THIS FOLDER enabled=${USE:-absent}; uri-open.reading.txt, am-start.txt)"
    resn PICKER-URI-USE 'a TAB pass reaches USE THIS FOLDER on that screen' 'not run: the picker did not open at the folder'
    resn PICKER-URI-ENTER 'Enter on USE THIS FOLDER finishes the picker' 'not run: the picker did not open at the folder'
    return 1
  fi
  # THE PASS: one key kind, from the untouched screen, Enter only on the node that carries the label.
  local i hit=0
  for i in $(seq 1 24); do
    probe_dump "uri-tab-$i" || { resn PICKER-URI-USE 'a TAB pass reaches USE THIS FOLDER on that screen' "the screen could not be read after $i TAB(s): $PROBE_WHY"; resn PICKER-URI-ENTER 'Enter on USE THIS FOLDER finishes the picker' 'not run: the pass could not be read'; return 1; }
    IFS=$'\t' read -r FCLS FLABEL USE ENAB LABELS < <(node_read "uri-tab-$i")
    printf 'tab %s focus=%s/%s use=%s\n' "$i" "${FCLS:-none}" "${FLABEL:-none}" "${USE:-none}" >> "$OUT/uri-tab.reading.txt"
    if [ "${FLABEL:-}" = 'USE THIS FOLDER' ] || [ "${FCLS:-}" = 'Button' ] && [ "${FLABEL:-}" = 'USE THIS FOLDER' ]; then hit=$i; break; fi
    key $TAB; sleep 0.3
  done
  if [ "$hit" -gt 0 ]; then
    res PICKER-URI-USE "a TAB pass reaches USE THIS FOLDER on the screen the picker opened at (TAB $hit of 24)" 1 "uri-tab-$hit.xml uri-tab.reading.txt"
    key $ENTER; sleep 2
    fgsnap focus | grep -E 'mCurrentFocus' | tr -d '\r' > "$OUT/uri-enter.window.txt"
    if grep -q 'documentsui' "$OUT/uri-enter.window.txt"; then
      resn PICKER-URI-ENTER 'Enter on USE THIS FOLDER finishes the picker' "the picker window still holds input focus after Enter: $(head -1 "$OUT/uri-enter.window.txt")"
    else
      res PICKER-URI-ENTER "Enter on USE THIS FOLDER finished the picker (input focus is no longer documentsui)" 1 "uri-enter.window.txt uri-tab-$hit.xml"
    fi
  else
    resn PICKER-URI-USE 'a TAB pass reaches USE THIS FOLDER on that screen' "no TAB in 24 put focus on USE THIS FOLDER (uri-tab.reading.txt)"
    resn PICKER-URI-ENTER 'Enter on USE THIS FOLDER finishes the picker' 'not run: USE THIS FOLDER was never reached'
  fi
  return 0
}
run_probe
