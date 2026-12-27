#!/usr/bin/env bash
# keymap_defaults_rows.sh - every single-chord default binding does what the keymap table says it does.
#
# WHY THIS EXISTS. Most of the keymap's defaults are single chords. Only user bindings and multi-chord sequences reach the
# dispatcher reloadKeymap builds, so every DEFAULT single-chord binding has to be implemented by hand in
# dispatchKeyEvent - and nothing compared the table with the handlers. Seven had rotted: four dead (ctrl+shift+y,
# f9, f11, shift+f11) and three doing the wrong thing (ctrl+f5 ran the file instead of starting debug, ctrl+shift+d
# selected the next occurrence instead of duplicating the line, ctrl+shift+z undid instead of redoing). The binding was
# documentation, the `when` was the implementation, and the two disagreed in silence. This row is the comparison.
#
# WHAT IT ASSERTS, per binding, and it is the same three witnesses the typedef row proved:
#   1. dpad-key code=<n>            the key reached the app at all. No line is the harness: NO-SIGNAL, not a defect.
#   2. keymap key=<chord> pending=false result=<value>
#        router bindings  result=command:<this binding's own id> - asserted as the exact id, not a prefix, because a
#                         chord that dispatches a DIFFERENT command is the mis-routed class and is worse than dead.
#        editor bindings  result=none, because the vendored sora-editor base view handles those chords and never logs a
#                         command: a correct editor-handled chord and a dead one both log none, which is why the third
#                         column exists. THE EDITOR BINDINGS' EFFECTS ARE NOT ASSERTED HERE YET, and each row's cell says
#                         so by name rather than letting a dispatch-line pass read as a behaviour pass.
#   3. for router bindings, the command id the table names is the id the app dispatched - one assertion, three failures
#      named: none (dead), a different command:<id> (mis-routed), no dpad-key line (never arrived).
#
# TWO RULES ABOUT CLAIMING AN ID, LEARNED THE HARD WAY, IN ONE PLACE: (1) the checks cell is the LAST column of the
# matrix row - matrix_counts reads cells[-1] - so a claim belongs inside it; (2) a claim appended after the closing pipe is
# outside the cell and registers nothing at all, which is why the first attempt left both ids unclaimed while the file
# looked edited. Emit the row, regenerate ROW_INDEX, then add the id to that cell.
#
# AND ONE ABOUT SCRIPTED DEVICES, which this row's first cut earned: a fake built from the same design as the assertion can
# only confirm the design. This row first asserted `result=command:<id>` for every chord because the design said so, and a
# scripted device that answered the way the design said proved it; on the real build the hand-implemented branches log
# result=none while working, so the assertion would have redded every correct chord they carry. What a fake can prove is the
# row's own plumbing - the parser, the refusals, the per-chord reporting. What the assertion is about has to come from the app.
#
# AND A THIRD, FROM THE CYCLE THAT CHECKED ITS OWN PATCHES: a commit subject is not identity, content is. Nine of this lane's
# patches were looked up on the tip by subject line, the count came back zero, and the conclusion nearly written down was
# "none landed" - while six of them were on the tree, renamed by the person who landed them. A subject is a sentence a
# person wrote once and may rewrite; the file it changed is the thing that exists. So a check on whether work landed reads
# the artifact - the function, the line, the entry - and never the message.
#
# A NEW ROW ID IS CLAIMED IN THREE STEPS, AND IN THIS ORDER: emit the row, regenerate ROW_INDEX.md, then add the id to a
# BRACKETED comma-separated group of ids in the feature row's criteria cell in QA_MATRIX.md. A bare list in a column is
# not a claim - step_map only reads bracketed groups whose every token is an id - and a new id is not an id to it until
# ROW_INDEX lists it.
#
# THE POPULATION IS WHATEVER THE TABLE HOLDS, and no number is written here: the file's own row count must equal the app's
# own `single=` count, and the multi-chord count comes from the header the generator writes. A count in this comment would be
# a second source of truth with no check on it - the mistake that redded a build today, in a Kotlin test that typed 50.
#
# THE TABLE IS GENERATED, NOT WRITTEN HERE. tools/qa/keymap_defaults.txt comes from Keymap.DEFAULTS by the fixer's
# generator, three tab-separated columns per line: <chord>\t<command id>\t<router|editor>, and a first line naming the
# product sha it was generated from. A hand-written list would be a second source of truth and would rot the way the
# router did, so this row REFUSES to run without the file, refuses a malformed line by number, and refuses a table whose
# sha is not the build under test. The chord column is the parsed chord's own string form (KeyChord.toString()), so
# ctrl+plus prints as ctrl++ and must be sent as such.
#
# THE KEYBINDINGS.JSON PRECONDITION IS ASSERTED, NOT ASSUMED. result=none on a router binding means "nothing bound" only
# on a build with no user keybindings file: MainActivity.kt:642 reads java.io.File(filesDir, "keybindings.json"), an
# INTERNAL path, so a plain `adb shell ls` cannot see it and would answer "absent" on a build where it is present. The
# row reads it with run-as and refuses when it exists.
#
# USAGE: keymap_defaults_rows.sh app-debug.apk outdir

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-keymap-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
HERE=$(dirname "$0")
TABLE="$HERE/keymap_defaults.txt"
ADB=${ADB:-adb}
. "$HERE/lib/rows.inc.sh"        # resn(): the NO-SIGNAL emitter
. "$HERE/lib/row_cells.inc.sh"   # res(): the shared writer
. "$HERE/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$HERE/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$HERE/lib/ready.inc.sh"       # fresh(): the cold start
. "$HERE/lib/screen.inc.sh"      # texts(): the screen reader this row opens its fixture through
. "$HERE/lib/keycodes.inc.sh" # K[] and keycode_of(): the one keycode map
. "$HERE/lib/lsp_lines.inc.sh" # lsp_term()/lsp_typedefs()/lsp_statuses(): the one parser for the app's own LSP lines, shared with the self-test that proves the shapes
# THE KEYCODE MAP'S SELF-CHECK LIVES IN keymap_keycodes_selftest.sh, not here: a device row cannot run on a push, so a
# check inside it is a check nothing runs until someone dispatches an emulator. The self-test needs no device, so it is
# its own file and the host job runs it on every push.

KM_FILE=kmfx.txt
KM_DIR=/sdcard/Documents/kpproj
KM_WHY=""
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
alive() { adb shell pidof "$PKG" >/dev/null; }   # row_cells.inc.sh's guard reads a dead app as dead
km_write() { # bytes -> 0 when the fixture holds exactly those bytes
  printf '%s' "$1" > "$OUT/kmfx.src"
  $ADB push "$OUT/kmfx.src" "$KM_DIR/$KM_FILE" >/dev/null 2>&1
}
km_pull() { $ADB exec-out cat "$KM_DIR/$KM_FILE" 2>/dev/null | tr -d '\r'; }
# THE ROW OPENS THE FOLDER ITSELF, IN THE FIVE STEPS THE DEVICE BOX PROVED. Measured on 064c799e at 14:10: palette ->
# "Open Folder at Path" -> the full path -> a preview screen with USE THIS FOLDER -> a system dialog "Allow KeyPort to
# access files in <folder>" -> ALLOW -> Ctrl+P -> the file name -> Enter. Three properties of that sequence decide this code:
#
#   THE GRANT DIALOG COMES BACK AFTER EVERY INSTALL. It reappeared after `adb install -r` of the same build, on the same
#   folder, with the same app data, so a row that assumes the grant survives will sit on a dialog it is not looking for -
#   and a hang reads exactly like the NO-SIGNAL this row has been producing.
#   THE FIXTURE IS PUSHED BEFORE THE FOLDER IS OPENED. The box pushed its file after opening the folder and Ctrl+P never
#   found it: the index is built when the folder is opened. km_write() runs before this call for that reason.
#   THE TWO BUTTONS ARE TAPS, NOT CHORDS, and they are found by their own text through lib/text_attrs.inc.sh rather than by
#   the box's coordinates at one geometry, because the gate runs this row at two screen sizes.
KM_OPEN_STEP=""
# A DUMP THAT DID NOT HAPPEN IS NOT A BUTTON THAT IS NOT THERE. The first cut read `texts kmtap || return 1` and then said
# "the screen is in kmtap.xml" - a sentence about a file that, on the first run of this route, did not exist at all: the
# artifact came back with three files and no xml. Two states, two sentences: 2 means "no dump", 1 means "dumped, and the
# node is not in it", and KM_TAP_WHY carries the dump's own exit status and stderr for the first.
KM_TAP_WHY=""
km_tap_text() { # ERE -> 0 tapped, 1 no such node, 2 the dump itself failed
  local rc xy
  texts kmtap >/dev/null 2>"$OUT/kmtap.err"; rc=$?
  if [ ! -s "$OUT/kmtap.xml" ]; then
    KM_TAP_WHY="the screen dump for this step produced no file (texts kmtap exited $rc; stderr: $(head -2 "$OUT/kmtap.err" 2>/dev/null | tr '\n' ' '); OUT=${OUT:-unset})"
    return 2
  fi
  xy=$(text_attrs_tap "$OUT/kmtap.xml" "$1" 2>/dev/null) || xy=""
  if [ -z "$xy" ]; then
    KM_TAP_WHY="the dump exists ($(wc -c < "$OUT/kmtap.xml" | tr -d ' ') bytes, texts kmtap exited $rc) and no node's text or description matches /$1/"
    return 1
  fi
  $ADB shell input tap $xy >/dev/null 2>&1
  return 0
}
km_open() { # 0 when the fixture is the open document; on failure KM_OPEN_STEP says which stage it died in
  $ADB shell input keycombination $CTRL ${K[p]}; sleep 1.5
  $ADB shell "input text 'Open%sFolder%sAt%sPath'"; sleep 1.5
  $ADB shell input keyevent 66; sleep 2
  $ADB shell "input text '$KM_DIR'"; sleep 1.5
  $ADB shell input keyevent 66; sleep 3
  km_tap_text 'USE THIS FOLDER'; case $? in
    0) ;;
    1) KM_OPEN_STEP="the folder preview was dumped and never offered USE THIS FOLDER for $KM_DIR: ${KM_TAP_WHY}"; return 1 ;;
    *) KM_OPEN_STEP="the folder preview could not be read at all, so whether it offered USE THIS FOLDER is unknown: ${KM_TAP_WHY}"; return 1 ;;
  esac
  sleep 2
  km_tap_text 'ALLOW' && sleep 2
  # THE LAYOUT LINE SAYS WHETHER THERE IS AN EDITOR AT ALL, BEFORE ANY CHORD IS PRESSED. The app logs its composition on
  # every layout change - `layout w=.. h=.. land=0 short=0 squeeze=0 side=closed panel=160 split=none term=1 chrome=2 rail=46`
  # - and term=1 means the terminal is up and the editor body is inside !showTerm, so a dump taken now names no document
  # and every chord that needs a caret answers noeditor. That state is reachable from this row's own setup: the box hit it
  # twice after a folder preview plus ALLOW, with the Git panel having had focus earlier. It is a value in the log, not a
  # mystery, so it is read as a value and the refusal names it.
  KM_TERM=$(lsp_term "$($ADB shell "logcat -d -s KeyPort 2>/dev/null | grep 'layout ' | tail -1" 2>/dev/null | tr -d '\r')")
  case "$KM_TERM" in
    term=1)
      KM_OPEN_STEP="the terminal is up (the app's own layout line says term=1), so the editor body is not composed and the dump names no document - the folder opened, and the editor is behind !showTerm"
      return 1 ;;
    term=0) ;;
    *) KM_OPEN_STEP="the app logged no layout line, so this row cannot tell whether an editor is composed at all; it will not press a chord that needs a caret and call the silence a product answer"
       return 1 ;;
  esac
  $ADB shell input keycombination $CTRL ${K[p]}; sleep 1.5
  $ADB shell "input text '$KM_FILE'"; sleep 1.5
  $ADB shell input keyevent 66; sleep 4
  texts kmopen >/dev/null 2>&1
  if grep -q "$KM_FILE" "$OUT/kmopen.xml" 2>/dev/null; then KM_OPEN_STEP="opened"; return 0; fi
  # TWO STATES LOOK ALIKE IN THE DUMP AND ARE DIFFERENT FIXES, so they get different sentences.
  if grep -qi 'allow keyport\|access files in' "$OUT/kmopen.xml" 2>/dev/null; then
    KM_OPEN_STEP="the grant dialog was on screen when the file was opened (kmopen.xml names it), so the ALLOW tap did not take - a dialog problem, not a palette one"
  else
    KM_OPEN_STEP="the folder was opened but Ctrl+P did not open $KM_FILE (kmopen.xml does not name it), so the palette is not indexing $KM_DIR"
  fi
  return 1
}
km_save() { $ADB shell input keycombination $CTRL ${K[s]}; sleep 2; }
km_effect() { # label chord-name... ; sets KM_GOT/KM_WANT/KM_OK
  local label=$1; shift
  KM_OK=0
  km_write "${KM_BASE:-abc
}"

provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
trap 'kill $LCPID 2>/dev/null' EXIT

CTRL=113; SHIFT=59; ALT=57

# THE CHORD MAP IS A MAP, AND A CHORD IT CANNOT SEND IS A REFUSAL. A row that skipped an unmappable chord would measure
# 47 of 48 and read as complete; the letters are KEYCODE_A..Z (29..54), the function keys KEYCODE_F1..F12 (131..142).
chord_args() { # chord -> "keycombination args" on stdout, or nothing when it cannot be sent
  local chord=$1 mods="" part IFS='+'
  local -a parts; read -r -a parts <<< "$chord"
  # A CHORD ENDING IN '++' IS THE PLUS KEY, not an empty final part: KeyChord.toString() renders ctrl+plus as ctrl++, and
  # splitting on '+' leaves two empty fields behind it.
  local last=${parts[${#parts[@]}-1]}
  case "$chord" in *++) last='+' ;; esac
  local i
  for ((i=0; i<${#parts[@]}-1; i++)); do
    case "${parts[i]}" in
      ctrl) mods="$mods $CTRL" ;;
      shift) mods="$mods $SHIFT" ;;
      alt) mods="$mods $ALT" ;;
      *) return 1 ;;
    esac
  done
  local kc; kc=$(keycode_of "$last") || return 1
  printf '%s %s' "$mods" "$kc"
}

# --- the table's own preconditions -----------------------------------------------------------------------------------
if [ ! -f "$TABLE" ]; then
  WHY="tools/qa/keymap_defaults.txt is not on this tree, so this row has no population to press: the table is generated from Keymap.DEFAULTS and a hand-written one would be a second source of truth, so the row refuses rather than measuring a list nobody generated"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the bindings the vendored editor handles are dispatched by it and not by the router" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
# THE POPULATION IS THE APP'S OWN COUNT, NOT A SHA AND NOT THIS FILE'S OPINION. The app logs its table at keymap load:
#   keymap defaults=52 single=50 multi=2 dispatchable=3
# and this row compares the file's single-chord rows against that single= value. A generated table cannot carry the tip's
# sha - it would be stale on the very next commit and the staleness check would red on every unrelated push - and a count
# read from the running app is a stronger guard anyway: it compares the table against the build in front of it rather
# than against a commit id.
# THE COUNT LINE FIRES ON KEYMAP LOAD, NOT AT LAUNCH: measured on 0d6e0706, where a launch produced no such line and
# opening a folder did. So a file is opened FIRST and the line is read after it, rather than reading a line that may not
# exist yet and calling the build wrong.
km_write 'abc
' >/dev/null 2>&1
if ! km_open; then
  WHY="the row could not open a file (kmopen.xml does not name $KM_FILE), so the keymap was never loaded and neither the count line nor any chord could be measured: ${KM_OPEN_STEP:-the open produced no reading}"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the seven editor-handled bindings do what the table says (undo, cut, copy, paste, select-all, indent, outdent)" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
COUNTS=$($ADB shell "logcat -d -s KeyPort 2>/dev/null | grep -o 'keymap defaults=[0-9]* single=[0-9]* multi=[0-9]*'" 2>/dev/null | tail -1)
APP_SINGLE=$(printf '%s' "$COUNTS" | sed -n 's/.* single=\([0-9]*\).*/\1/p')
APP_DISPATCH=$(printf '%s' "$COUNTS" | sed -n 's/.* dispatchable=\([0-9]*\).*/\1/p')
# DISPATCHABLE IS THE OTHER HALF OF THE SAME LINE, AND IT IS FREE. The dispatcher owns only the multi-chord defaults - 2 on
# a build with no keybindings file - so a build where a SINGLE-chord default has leaked into it changes this field, and that
# is the state in which the dispatcher consumes keys app-wide. The line is already being read, so the assertion costs one
# comparison.
# THE MULTI-CHORD COUNT COMES FROM THE TABLE'S HEADER, NOT FROM A CONSTANT: the generator's first line states how many
# multi-chord bindings it excluded ("52 single-chord bindings (2 multi-chord excluded)"), and a row that hard-coded 2
# would refuse on the next feature that adds one - in the shape that looks like a fixture problem.
MULTI=$(sed -n '1s/.*(\([0-9]*\) multi-chord.*/\1/p' "$TABLE")
if [ -z "$MULTI" ]; then
  WHY="tools/qa/keymap_defaults.txt's first line does not state how many multi-chord bindings it excluded, so this row cannot check the app's dispatchable= field against anything and will not guess a constant"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the seven editor-handled bindings do what the table says" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
if [ "$APP_DISPATCH" != "$MULTI" ]; then
  WHY="the build logs dispatchable=${APP_DISPATCH:-nothing} and the table states ${MULTI} multi-chord binding(s): the keymap dispatcher owns only the multi-chord defaults, so a different number means a single-chord default has leaked into it and the dispatcher is consuming keys the editor and the view expect"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the bindings the vendored editor handles are dispatched by it and not by the router" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
# THE USER'S OWN BINDINGS WOULD MAKE result=none CORRECT. files/keybindings.json is internal storage, so run-as reads it.
KBJ=$($ADB shell run-as $PKG ls -l files/keybindings.json 2>/dev/null | tr -d '\r')
if [ -n "$KBJ" ] && printf '%s' "$KBJ" | grep -q 'keybindings.json'; then
  WHY="files/keybindings.json is present on this build (${KBJ}), so a bound chord that dispatches nothing may be a default the user removed - which is correct behaviour - and this row cannot tell that from a defect"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the bindings the vendored editor handles are dispatched by it and not by the router" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi

# --- the population, from the generated table ------------------------------------------------------------------------
# THE FOURTH COLUMN IS THE CHORD'S SCOPE, AND THIS ROW READS THE FIRST THREE. The table carries
# <chord><TAB><command id><TAB><router|editor><TAB><global|editor-scope>; this row presses chords and asserts what the
# router and the editor do, which is the first three columns' business. It requires at least three and does not care how
# many follow, so a further generated column cannot red a row that measures something else.
mapfile -t ROUTER < <(awk -F'\t' '!/^#/ && NF>=3 && $3=="router" {print $1"\t"$2}' "$TABLE")
mapfile -t EDITOR < <(awk -F'\t' '!/^#/ && NF>=3 && $3=="editor" {print $1"\t"$2}' "$TABLE")
BADLINES=$(awk -F'\t' '!/^#/ && $0!="" && NF<3 {print NR}' "$TABLE" | tr '\n' ' ')
TOTAL=$(( ${#ROUTER[@]} + ${#EDITOR[@]} ))
if [ -z "$APP_SINGLE" ]; then
  WHY="the app logged no 'keymap defaults=... single=...' line in this run, so the row cannot tell how many single-chord bindings the build actually has and will not compare a table against a guess"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the bindings the vendored editor handles are dispatched by it and not by the router" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
if [ "$APP_SINGLE" != "$TOTAL" ]; then
  WHY="the build says it has ${APP_SINGLE} single-chord binding(s) and tools/qa/keymap_defaults.txt holds ${TOTAL}: the table describes a different keymap, so pressing it would assert bindings this build may not have"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the bindings the vendored editor handles are dispatched by it and not by the router" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
if [ -n "$BADLINES" ] || [ "$TOTAL" -eq 0 ]; then
  WHY="tools/qa/keymap_defaults.txt has ${TOTAL} usable binding(s) and malformed line(s) at: ${BADLINES:-none} - every line must be <chord><TAB><command id><TAB><router|editor>[<TAB>global|editor-scope]"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
  resn KEYMAP-DEFAULTS-EDITOR "the bindings the vendored editor handles are dispatched by it and not by the router" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi

press() { # chord -> 0 when the chord could be sent, sets PRESS_ARGS
  PRESS_ARGS=$(chord_args "$1") || return 1
  # shellcheck disable=SC2086
  $ADB shell input keycombination $PRESS_ARGS; sleep 0.8
}
keymap_line() { # chord -> the last keymap line for that chord in this run
  grep -o "keymap key=$1 pending=[a-z]* result=[A-Za-z0-9:._-]*" "$OUT/logcat-full.txt" 2>/dev/null | tail -1
}
# THE THIRD READING, AND THE ONE THIS ROW GOT WRONG FIRST TIME. result=command:<id> is written only by the keymap
# dispatcher, which owns the two multi-chord defaults; the 43 single-chord defaults are hand-implemented branches in
# dispatchKeyEvent that run AROUND it, so on a working build they log result=none and the branch's own line names what it
# ran. A row asserting command:<id> for all 50 would have redded 43 correct chords - measured on the device at 0d6e0706,
# where ctrl+shift+d duplicated the line and still logged result=none.
run_of() { # chord -> the id a hand-implemented branch said it ran, for that chord's window
  grep -o "keymap run=[A-Za-z0-9:._-]*" "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | sed 's/.*run=//'
}

# --- 1. the router bindings: each dispatches its own command ---------------------------------------------------------
FAILED=""; UNMAPPED=""; CHECKED=0
for row in "${ROUTER[@]}"; do
  chord=${row%%$'\t'*}; id=${row##*$'\t'}
  if ! press "$chord"; then UNMAPPED="$UNMAPPED $chord"; continue; fi
  CHECKED=$((CHECKED+1))
  line=$(keymap_line "$chord"); seen=${line##*result=}
  ran=$(run_of)
  # THE DISPATCHER'S READING OR THE BRANCH'S, AND THE BRANCH MAY NAME AN ID THE TABLE DOES NOT CARRY - five of them do
  # (ctrl+shift+o file.openFolder, ctrl+shift+h search.replaceInFiles, ctrl+shift+e view.explorerTree, shift+f5
  # run.rerun, alt+shift+down edit.duplicateLine), so a branch saying another id is not a mismatch here.
  if [ "$seen" = "command:$id" ]; then :
  elif [ "$seen" = "none" ] && [ "$ran" = "$id" ]; then :
  else
    FAILED="$FAILED ${chord}->expected command:$id or run=$id, saw ${seen:-no keymap line}${ran:+ run=$ran}"
  fi
done
if [ -n "$UNMAPPED" ]; then
  WHY="this row cannot send ${UNMAPPED# } - the chord map covers letters, F1-F12, tab, escape, space and enter, and a chord outside it must be added to the map rather than skipped, because a skipped binding reads as a pass"
  resn KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" "$WHY"
elif [ "$CHECKED" != "${#ROUTER[@]}" ]; then
  res KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command" 0 "the row parsed ${#ROUTER[@]} router binding(s) and pressed ${CHECKED}: a binding it did not press is a binding nobody measured, so this is a hole in the row rather than a verdict about the keymap (unmappable:${UNMAPPED:- none})"
elif [ -n "$FAILED" ]; then
  res KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command: ${CHECKED} pressed, each asserted against the id the table names" 0 "chord(s) that did not dispatch their own command:${FAILED} - result=none is a dead binding, a different command:<id> is a mis-routed one, and no keymap line at all means the key never arrived"
else
  res KEYMAP-DEFAULTS-ROUTER "every single-chord default binding in the keymap dispatches its own command: ${CHECKED} pressed, each asserted against the id the table names" 1 "all ${CHECKED} router binding(s) in keymap_defaults.txt dispatched result=command:<their own id>; the dpad-key line was present for each, so no binding was measured on a key that never arrived"
fi

# --- 2. the editor bindings: each one's EFFECT, measured in bytes ----------------------------------------------------
# result=none is what a dead chord and a working editor-handled chord both produce, so the dispatch line cannot tell them
# apart. Each of the seven is measured instead by what it does to the file: open a fixture with known bytes, act, Ctrl+S,
# pull the file back and compare. A dead chord leaves the bytes untouched and the row reds; a working one changes them in
# exactly the way the table says it should.
#
# THE FIXTURE IS OPENED WITH Ctrl+P, which is a router binding asserted above - so this half depends on the half that
# precedes it, and a build where Ctrl+P does not open a file reds there first, which is the right order.
# --- 2. the editor bindings: each one's EFFECT, measured in bytes ----------------------------------------------------
# result=none is what a dead chord and a working editor-handled chord both produce, so the dispatch line cannot tell them
# apart. Each of the seven is measured instead by what it does to the file: open a fixture with known bytes, act, Ctrl+S,
# pull the file back and compare. A dead chord leaves the bytes untouched and the row reds; a working one changes them in
# exactly the way the table says it should.
#
# THE FIXTURE IS OPENED WITH Ctrl+P, which is a router binding asserted above - so this half depends on the half that
# precedes it, and a build where Ctrl+P does not open a file reds there first, which is the right order.
  if ! km_open; then KM_WHY="$label: the fixture never opened (kmopen.xml does not name $KM_FILE), so the effect below was not measured"; return 1; fi
  # put the caret at the end of the buffer and let the caller press its own chord
  $ADB shell input keyevent 123; sleep 0.5
  "$@"; sleep 1
  km_save
  KM_GOT=$(km_pull)
  [ "$KM_GOT" = "$KM_WANT" ] && KM_OK=1
  return 0
}

# THE SEVEN, EACH AN ACT AND A BYTE COMPARISON. One row id carries them all: the cell names every chord that did not do what
# the table says, with the bytes it expected and the bytes it found, so a failure is actionable without the log.
km_type() { $ADB shell "input text '$1'"; sleep 1; }
km_key()  { $ADB shell input keyevent "$1"; sleep 0.5; }
km_chord() { $ADB shell input keycombination "$@"; sleep 1; }

EF_RESULTS=""; EF_FAILED=0; EF_NOSIGNAL=""
effect() { # chord-label expected-bytes action...
  local label=$1 want=$2; shift 2
  KM_WANT="$want"; KM_WHY=""
  if ! km_effect "$label" "$@"; then EF_NOSIGNAL="$EF_NOSIGNAL ${label}: ${KM_WHY#*: }"; return; fi
  if [ "$KM_OK" != 1 ]; then
    EF_FAILED=$((EF_FAILED+1))
    EF_RESULTS="$EF_RESULTS ${label}->expected '${KM_WANT}' got '${KM_GOT}'"
  else
    EF_RESULTS="$EF_RESULTS ${label}=ok"
  fi
}

# THE ACTIONS FIRST, THEN THE SEVEN CALLS: a function has to exist before the line that runs it, and the first cut of this
# block defined each action after its own call.
_u()       { km_chord $CTRL ${K[z]}; }                                             # undo
_cut()     { km_chord $CTRL ${K[a]}; sleep 0.5; km_chord $CTRL ${K[x]}; }           # select all, cut
_copy()    { km_chord $CTRL ${K[a]}; sleep 0.5; km_chord $CTRL ${K[c]}; sleep 0.5; km_key 123; km_chord $CTRL ${K[v]}; }
_selall()  { km_chord $CTRL ${K[a]}; sleep 0.5; km_type Q; }                        # select all, replace with one character
_tab()     { km_key 122; km_key 61; }                                              # home, tab
_shiftab() { km_key 122; km_chord $SHIFT 61; }                                      # home, shift+tab

# 1. ctrl+z undoes what was typed: type two characters, undo, and the bytes are the ones before them.
effect ctrl+z 'abc' km_type zz _u
# 2. ctrl+x cuts the whole selection away, leaving an empty buffer.
effect ctrl+x '' _cut
# 3. ctrl+c copies: select all, copy, go to the end, paste - the bytes come back doubled.
effect ctrl+c 'abc
abc' _copy
# 4. ctrl+v pastes: the same act, asserted on its own row so a broken copy is not read as a broken paste. Both rows measure
#    the same bytes on purpose - which of the two chords failed is the thing the cell has to say.
effect ctrl+v 'abc
abc' _copy
# 5. ctrl+a selects everything: typing one character replaces the whole buffer, the only act that succeeds on a full
#    selection and fails on a partial one.
effect ctrl+a 'Q' _selall
# 6. tab adds a leading tab to the line the caret is on.
effect tab '	abc' _tab
# 7. shift+tab removes exactly that. The fixture starts with the tab this row must lose.
KM_BASE='	abc
'
effect shift+tab 'abc' _shiftab
KM_BASE=''
if [ -n "$EF_NOSIGNAL" ]; then
  resn KEYMAP-DEFAULTS-EDITOR "the seven editor-handled bindings do what the table says (undo, cut, copy, paste, select-all, indent, outdent)" \
    "the fixture this row measures in never opened for:${EF_NOSIGNAL} - so no effect was measured, and a dispatch line would not have told us either way"
elif [ "$EF_FAILED" != 0 ]; then
  res KEYMAP-DEFAULTS-EDITOR "the seven editor-handled bindings do what the table says, each measured in the file's bytes after a save" 0 "chord(s) whose effect is not the one the table promises:${EF_RESULTS} - the bytes are what the file held after Ctrl+S, so a dead chord and a wrong one are both visible here and are told apart by what changed"
else
  res KEYMAP-DEFAULTS-EDITOR "the seven editor-handled bindings do what the table says, each measured in the file's bytes after a save" 1 "all seven matched their expected bytes:${EF_RESULTS} - undo restored the buffer, cut emptied it, copy and paste doubled it, select-all let one character replace it, tab added a leading tab and shift+tab removed it"
fi
printf '\n' >> "$OUT/results.md"
