#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort Python-tool rows: format on save, and the docstring stub. Usage: python_tools_rows.sh app-debug.apk outdir
#
# A DRAFT FOR QA TO ADOPT. It is written to this tree's conventions - res/resn from the library, one fixture per row, a
# control leg beside every asserting leg - but it has never run on a device, and the group that dispatches it
# (qa-multi.yml) and its place in the full gate's script list are QA's. Landing a script nobody dispatched would be a row
# that looks like coverage and measures nothing, which is the defect this file is meant to avoid, not repeat.
#
# WHAT THESE FOUR ROWS PROVE, AND WHY EACH CONTROL IS BESIDE ITS ROW
#   PY-FORMAT-SAVE-CTL  with the flag off, Ctrl+S writes the bytes the buffer holds and no formatter runs
#   PY-FORMAT-SAVE      with the flag on, Ctrl+S writes the FORMATTED bytes, and the said channel says so
#   PY-DOCSTRING-CTL    a function that already has a docstring is refused, the bytes do not move, and the refusal names
#                       the reason
#   PY-DOCSTRING        a function without one gets the stub, at the function's own indentation, with its parameters
#
#   A CONTROL LEG IS NOT DECORATION. Without PY-FORMAT-SAVE-CTL, PY-FORMAT-SAVE passes on a build where the file was
#   already formatted before the press - the fixture is unformatted on purpose, and the control is what proves the press
#   is what changed it. Without PY-DOCSTRING-CTL, PY-DOCSTRING passes on a build that inserts a stub anywhere it likes,
#   including over a docstring that already exists. And a refusal has to be measured as a refusal: the control's bytes
#   must not move, or a leg that refuses looks exactly like a leg that crashed.
#
# THE TWO READERS ARE QA'S, IN lib/logcount.inc.sh, AND NEITHER ONE PRINTS ANYTHING. The contract, as QA stated it - this
# paragraph is the only place it is written down here, so a reader who changes a call site changes this too:
#   logmark                              -> prints a mark (a line number) that a log read starts from
#   logcount_capture <pattern> <mark|->  -> sets LC_N to the number of matching lines since the mark ("-" = the whole log)
#                                           and returns 1 when the read itself failed, with the reason in LC_WHY
#   count_read <file> <pattern>          -> sets LC_N to the number of matches in a dump or a file, and returns 1 when the
#                                           read itself failed, with the reason in LC_WHY
#   SO NOT `n=$(count_read ...)`: a function that sets a variable and returns a status has no stdout to capture, and the
#   capture would be an empty string that reads as a zero - the exact shape QA has spent the day removing. Every read here
#   is `if ! reader ...; then NOSIG="$LC_WHY"; else n=$LC_N; fi`, and a read that failed writes NO-SIGNAL with LC_WHY
#   rather than a verdict about the feature.
#
# THE LOG WINDOW IS ESTABLISHED AS A MARK, NOT ASSUMED INSIDE THE READER. Each row takes its own logmark before it presses
# anything, so a line from an earlier row cannot count for this one.
#
# THE FIXTURES ARE REAL FILES IN /sdcard/Documents/kpproj, pushed and pulled with adb, the route the F16 rows already use.
# They are opened with Ctrl+P inside the workspace those rows establish, so this script depends on a folder being open -
# the same precondition every row driver in this tree has, and the reason a fixture that never opens is written NO-SIGNAL
# by name rather than read as "the feature did nothing".

# --- the decisions, at file scope so helper_defs_check can see them ------------------------------------------------
fmt_ok() { # bytes_hold_formatted(1/0) bytes_hold_original(1/0) said_format_saved(n)
  [ "$1" = 1 ] && [ "$2" = 0 ] && [ "$3" -ge 1 ]
}
fmt_off_ok() { # bytes_hold_original(1/0) said_format_saved(n)
  [ "$1" = 1 ] && [ "$2" -eq 0 ]
}
stub_ok() { # has_summary(1/0) has_args(1/0) has_url(1/0) has_timeout(1/0) body_still_there(1/0) has_closing_quotes(1/0)
  # THE CLOSING TRIPLE QUOTE IS PART OF THE STUB. Without it a header and an Args section with no terminator passes, and
  # that file does not import: the docstring runs on to the end of the function and the stub is a syntax error the reader
  # has to find themselves.
  [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" = 1 ] && [ "$4" = 1 ] && [ "$5" = 1 ] && [ "$6" = 1 ]
}
refused_ok() { # bytes_unchanged(1/0) said_docstring_none(n) said_reason(1/0)
  [ "$1" = 1 ] && [ "$2" -ge 1 ] && [ "$3" = 1 ]
}
# THE SELF-TEST'S OWN EMITTER, AT FILE SCOPE. Defined inside the --self-test branch it is invisible to
# helper_defs_check, which reads a definition as a name at the start of a line - the exact shape the F16 rows record
# as a defect they already paid for.
expect() { # label want got
  if [ "$2" = "$3" ]; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s (want %s got %s)\n' "$1" "$2" "$3"; SELF_TEST_FAILED=$((SELF_TEST_FAILED+1)); fi
}
SELF_TEST_FAILED=0

if [ "${1:-}" = "--self-test" ]; then
  expect 'formatted bytes, no unformatted line, format.saved present' 1 "$(fmt_ok 1 0 1 && echo 1 || echo 0)"
  expect 'original bytes still there: the format did not happen'     0 "$(fmt_ok 1 1 1 && echo 1 || echo 0)"
  expect 'formatted but nothing said on the channel'                 0 "$(fmt_ok 1 0 0 && echo 1 || echo 0)"
  expect 'flag off, bytes untouched, no save line'                   1 "$(fmt_off_ok 1 0 && echo 1 || echo 0)"
  expect 'flag off but the file was formatted anyway'                0 "$(fmt_off_ok 0 0 && echo 1 || echo 0)"
  expect 'a full stub in a moved buffer'                             1 "$(stub_ok 1 1 1 1 1 1 && echo 1 || echo 0)"
  expect 'a stub missing its Args section'                           0 "$(stub_ok 1 0 1 1 1 1 && echo 1 || echo 0)"
  expect 'a stub that did not change the file'                       0 "$(stub_ok 1 1 1 1 0 1 && echo 1 || echo 0)"
  expect 'a stub with no closing triple quote'                       0 "$(stub_ok 1 1 1 1 1 0 && echo 1 || echo 0)"
  expect 'a refusal with the bytes held and the reason named'        1 "$(refused_ok 1 1 1 && echo 1 || echo 0)"
  expect 'a refusal whose bytes moved is not a refusal'              0 "$(refused_ok 0 1 1 && echo 1 || echo 0)"
  exit "$SELF_TEST_FAILED"
fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # the ledger names the build it measured (report 2026-12-26-0a6c20b0)
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }   # single-quoted for the device shell: ( ) & ; < > | are literal
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"        # dump(): a failed dump is a named failure, not an empty screen
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"  # crashed(): the log window this row owns
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res()
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"        # resn(): NO-SIGNAL with its cause named
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"       # fresh(): the cold start, bounded and able to fail
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"         # crashed(), which row_cells calls on every cell
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"     # the all-files grant the folder needs
. "$(cd "$(dirname "$0")" && pwd)/lib/unrun_rows.inc.sh"  # unrun_rows_flush(): every declared id the ledger is missing
. "$(cd "$(dirname "$0")" && pwd)/lib/logcount.inc.sh"    # logmark(), logcount_capture(), count_read(): QA's readers
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"   # texts(), status(), tapt(): the readers the libs below call
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"      # crashed(): row_cells' guard asks whether the app died
# alive() IS THE DRIVER'S OWN, because it needs $PKG and every driver that uses the row guard defines it. A library that
# calls it without defining it is the silent failure lib/openfile.inc.sh's header describes: command not found at the
# first call, the guard's own read returns nothing, and the cell abstains two steps later in the product's language.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }

# THE READERS ARE REQUIRED, AND THEIR ABSENCE IS A HARNESS FAILURE, NOT A VERDICT. exit 2 is this tree's "the harness
# could not run" (tools/junit.sh carries the same rule), so a run that never started can never be read as a green.
for _fn in logmark logcount_capture count_read; do
  command -v "$_fn" >/dev/null || {
    echo "FATAL: $_fn is not defined after sourcing lib/logcount.inc.sh, so this row has no way to read a log or a file that is not a bare grep. Refusing to run." >&2
    exit 2
  }
done

DIR=/sdcard/Documents/kpproj
adb shell mkdir -p "$DIR"
# THE FIXTURES ARE DELIBERATELY SMALL AND DELIBERATELY UNFORMATTED. bad_fmt.py is one assignment black rewrites (x=1 ->
# x = 1); plain_doc.py is a def whose signature names two parameters, one with a default, so the stub's Args section has
# something to be wrong about; has_doc.py already carries a docstring, which is the control's whole subject.
printf 'x=1\ny=2\n' > "$OUT/bad_fmt.py"
printf 'def fetch(url, timeout=30):\n    return url\n' > "$OUT/plain_doc.py"
printf 'def done(a):\n    """Already documented."""\n    return a\n' > "$OUT/has_doc.py"
adb push "$OUT/bad_fmt.py" "$DIR/bad_fmt.py" >/dev/null
adb push "$OUT/plain_doc.py" "$DIR/plain_doc.py" >/dev/null
adb push "$OUT/has_doc.py" "$DIR/has_doc.py" >/dev/null
PUSHED=$(adb shell "ls $DIR 2>/dev/null" | tr -d '\r')
for f in bad_fmt.py plain_doc.py has_doc.py; do
  case "$PUSHED" in *"$f"*) : ;; *) echo "FATAL: $f did not reach $DIR, so every row below would measure an empty file" >&2; exit 2 ;; esac
done

# open_file NAME: Ctrl+P, type the name, Enter. The workspace has to be open already (see the header).
open_file() {
  ctrl p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2
}
# The name the app says it has open, read from a dump, so a row that opened the wrong tab says so instead of measuring it.
open_name() { dump "$1" >/dev/null; grep -o "text=\"$2\"" "$OUT/$1.xml" | head -1 | sed 's/text="//;s/"$//'; }
# The device copy, pulled fresh after a save. A pull that failed leaves no file, which is NO-SIGNAL and not a zero.
pull() { rm -f "$OUT/$1.pulled"; adb pull "$DIR/$1" "$OUT/$1.pulled" >/dev/null 2>&1 && [ -f "$OUT/$1.pulled" ]; }
# palcmd NAME: Ctrl+Shift+P, type, Enter. The NAME is the command's full name as MainActivity lists it, because a
# prefix rides whatever row the ranking puts first - palcmd_targets.tsv declares each one and palcmd_check.py holds the
# ranking to it.
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }

# --- PY-FORMAT-SAVE-CTL: the flag off, so nothing formats ------------------------------------------------------------
MARK=$(logmark)
fresh; open_file bad_fmt.py
if [ -z "$(open_name ctl_open bad_fmt.py)" ]; then
  resn PY-FORMAT-SAVE-CTL "with format on save off, Ctrl+S writes the buffer and no formatter runs" "the fixture never opened (no node naming bad_fmt.py in ctl_open.xml), so the press below measured a screen this row did not set up"
else
  ctrl s; sleep 3; shot fmt-off
  if ! pull bad_fmt.py; then
    resn PY-FORMAT-SAVE-CTL "with format on save off, Ctrl+S writes the buffer and no formatter runs" "the file could not be pulled back from $DIR after the save, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/bad_fmt.py.pulled" '^x=1$'; then NOSIG="original bytes: $LC_WHY"; ORIG=0; else ORIG=$LC_N; fi
    if ! count_read "$OUT/bad_fmt.py.pulled" '^x = 1$'; then NOSIG="${NOSIG:+$NOSIG; }formatted bytes: $LC_WHY"; FMT=0; else FMT=$LC_N; fi
    if ! logcount_capture 'format.saved' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; SAVED=0; else SAVED=$LC_N; fi
    if [ -n "$NOSIG" ]; then
      resn PY-FORMAT-SAVE-CTL "with format on save off, Ctrl+S writes the buffer and no formatter runs" "a read failed ($NOSIG), so there is no reading to judge"
    else
      res PY-FORMAT-SAVE-CTL "with format on save off, Ctrl+S writes the buffer and no formatter runs: the file still holds 'x=1' ($ORIG) and no 'x = 1' ($FMT), and the said channel carries no format.saved line since the mark ($SAVED)" \
        "$(fmt_off_ok "$([ "$ORIG" -ge 1 ] && echo 1 || echo 0)" "$SAVED" && echo 1 || echo 0)" \
        "see fmt-off.png; pulled bytes: x=1 count $ORIG, x = 1 count $FMT; logcount_capture format.saved from mark $MARK = $SAVED. THE OFF-STATE IS ASSUMED, NOT SET BY THIS ROW: it is the build default, and a build or an earlier run that left the flag on would red here for a reason that is not this row's"
    fi
  fi
fi

# --- PY-FORMAT-SAVE: the flag on, so the save carries the formatter's answer -----------------------------------------
palcmd "File: Toggle Format on Save (Python)"
MARK=$(logmark)
open_file bad_fmt.py
if [ -z "$(open_name fmt_on bad_fmt.py)" ]; then
  resn PY-FORMAT-SAVE "with format on save on, Ctrl+S writes the formatted bytes and says so" "the fixture never opened (no node naming bad_fmt.py in fmt_on.xml), so the press below measured a screen this row did not set up"
else
  ctrl s; sleep 5; shot fmt-on
  if ! pull bad_fmt.py; then
    resn PY-FORMAT-SAVE "with format on save on, Ctrl+S writes the formatted bytes and says so" "the file could not be pulled back from $DIR after the save, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/bad_fmt.py.pulled" '^x = 1$'; then NOSIG="formatted bytes: $LC_WHY"; FMT=0; else FMT=$LC_N; fi
    if ! count_read "$OUT/bad_fmt.py.pulled" '^x=1$'; then NOSIG="${NOSIG:+$NOSIG; }original bytes: $LC_WHY"; ORIG=0; else ORIG=$LC_N; fi
    if ! logcount_capture 'format.saved' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; SAVED=0; else SAVED=$LC_N; fi
    if [ -n "$NOSIG" ]; then
      resn PY-FORMAT-SAVE "with format on save on, Ctrl+S writes the formatted bytes and says so" "a read failed ($NOSIG), so there is no reading to judge"
    else
      # THE UNFORMATTED LINE IS READ FOR ITS REASON, NOT IGNORED: a build that saved without formatting is a red, and the
      # cell names the reason the app gave, so the next reader does not have to guess between "no server" and "black
      # refused this file".
      # FROM THE MARK WINDOW, NOT THE WHOLE LOG: tail -1 over every line would let an earlier row's refusal answer this
      # row's question - the same GATE rule the mark exists for, applied to the sentence that is read for its reason.
      WHY=""
      WINDOW="$OUT/fmt-on-window.txt"
      if tail -n +$((MARK + 1)) "$OUT/logcat-full.txt" > "$WINDOW" 2>/dev/null; then
        if logcount_capture 'format.unformatted' "$MARK"; then [ "$LC_N" -ge 1 ] && WHY=$(grep -o 'Saved without formatting: [^"]*' "$WINDOW" | tail -1 | cut -c1-120); fi
      else
        NOSIG="${NOSIG:+$NOSIG; }the log window after mark $MARK could not be read"
      fi
      res PY-FORMAT-SAVE "with format on save on, Ctrl+S writes the formatted bytes and says so: the file holds 'x = 1' ($FMT) and no 'x=1' ($ORIG), format.saved is on the channel since the mark ($SAVED)${WHY:+; the app said it saved UNFORMATTED: $WHY}" \
        "$(fmt_ok "$([ "$FMT" -ge 1 ] && echo 1 || echo 0)" "$([ "$ORIG" -ge 1 ] && echo 1 || echo 0)" "$SAVED" && echo 1 || echo 0)" \
        "see fmt-on.png; pulled bytes: x = 1 count $FMT, x=1 count $ORIG; logcount_capture format.saved from mark $MARK = $SAVED${WHY:+; format.unformatted said '$WHY'}"
    fi
  fi
fi

# --- PY-DOCSTRING-CTL: a function that already has one is refused, and the bytes do not move -------------------------
MARK=$(logmark)
open_file has_doc.py
if [ -z "$(open_name doc_ctl has_doc.py)" ]; then
  resn PY-DOCSTRING-CTL "a function that already has a docstring is refused by name and the file does not change" "the fixture never opened (no node naming has_doc.py in doc_ctl.xml), so the press below measured a screen this row did not set up"
else
  key enter; sleep 1     # put the caret on the function's body line
  palcmd "Python: Insert Docstring"
  ctrl s; sleep 3; shot doc-ctl
  if ! pull has_doc.py; then
    resn PY-DOCSTRING-CTL "a function that already has a docstring is refused by name and the file does not change" "the file could not be pulled back from $DIR after the press, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/has_doc.py.pulled" 'TODO: describe'; then NOSIG="stub bytes: $LC_WHY"; STUB=0; else STUB=$LC_N; fi
    if ! count_read "$OUT/has_doc.py.pulled" 'Already documented'; then NOSIG="${NOSIG:+$NOSIG; }kept docstring: $LC_WHY"; KEPT=0; else KEPT=$LC_N; fi
    if ! logcount_capture 'docstring.none' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; NONE=0; else NONE=$LC_N; fi
    # READ FROM THE MARK WINDOW, AND A FAILED READ IS NO-SIGNAL. Two defects lived in the two lines that used to be here:
    # tail -1 over the whole log lets a rejection written by an earlier row satisfy this row's question, and
    # printf|grep -c hides grep's failure (2) behind its no-match status (1), so a failed read became REASON=0 - which this
    # row then read as "the refusal is absent" and redded on its own tooling. grep -q with three branches keeps them apart.
    WHY=""
    WINDOW="$OUT/doc-ctl-window.txt"
    if ! tail -n +$((MARK + 1)) "$OUT/logcat-full.txt" > "$WINDOW" 2>/dev/null; then
      NOSIG="${NOSIG:+$NOSIG; }the log window after mark $MARK could not be read"
    fi
    if [ -s "$WINDOW" ]; then WHY=$(grep -o 'Insert Docstring: [^"]*' "$WINDOW" | tail -1 | cut -c1-120); fi
    REASON=0
    if [ -s "$WINDOW" ]; then
      grep -q 'already has a docstring' "$WINDOW"; _rc=$?
      case "$_rc" in
        0) REASON=1 ;;
        1) REASON=0 ;;
        *) NOSIG="${NOSIG:+$NOSIG; }the reason line could not be read (grep rc=$_rc)" ;;
      esac
    fi
    if [ -n "$NOSIG" ]; then
      resn PY-DOCSTRING-CTL "a function that already has a docstring is refused by name and the file does not change" "a read failed ($NOSIG), so there is no reading to judge"
    else
      res PY-DOCSTRING-CTL "a function that already has a docstring is refused by name and the file does not change: no stub was written ($STUB), the existing docstring is still there ($KEPT), the said channel carries the refusal since the mark ($NONE) and it names the reason ('$WHY')" \
        "$(refused_ok "$([ "$STUB" -eq 0 ] && [ "$KEPT" -ge 1 ] && echo 1 || echo 0)" "$NONE" "$([ "${REASON:-0}" -ge 1 ] && echo 1 || echo 0)" && echo 1 || echo 0)" \
        "see doc-ctl.png; pulled bytes: TODO count $STUB, existing docstring count $KEPT; logcount_capture docstring.none from mark $MARK = $NONE; refusal line '${WHY:-none}'"
    fi
  fi
fi

# --- PY-DOCSTRING: a function without one gets the stub, indented to its own body -----------------------------------
MARK=$(logmark)
open_file plain_doc.py
if [ -z "$(open_name doc_on plain_doc.py)" ]; then
  resn PY-DOCSTRING "a function without a docstring gets the stub at its own indentation with its parameters" "the fixture never opened (no node naming plain_doc.py in doc_on.xml), so the press below measured a screen this row did not set up"
else
  key enter; sleep 1     # caret onto the body line, which is what PyDocstring walks up from
  palcmd "Python: Insert Docstring"
  ctrl s; sleep 3; shot doc-on
  if ! pull plain_doc.py; then
    resn PY-DOCSTRING "a function without a docstring gets the stub at its own indentation with its parameters" "the file could not be pulled back from $DIR after the press, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/plain_doc.py.pulled" '^    """TODO: describe fetch\.$'; then NOSIG="summary line: $LC_WHY"; SUM=0; else SUM=$LC_N; fi
    if ! count_read "$OUT/plain_doc.py.pulled" '^    Args:$'; then NOSIG="${NOSIG:+$NOSIG; }Args header: $LC_WHY"; ARGS=0; else ARGS=$LC_N; fi
    if ! count_read "$OUT/plain_doc.py.pulled" '^        url: TODO$'; then NOSIG="${NOSIG:+$NOSIG; }url line: $LC_WHY"; URLN=0; else URLN=$LC_N; fi
    if ! count_read "$OUT/plain_doc.py.pulled" '^        timeout: TODO$'; then NOSIG="${NOSIG:+$NOSIG; }timeout line: $LC_WHY"; TON=0; else TON=$LC_N; fi
    if ! count_read "$OUT/plain_doc.py.pulled" 'return url'; then NOSIG="${NOSIG:+$NOSIG; }body line: $LC_WHY"; MOVED=0; else MOVED=$LC_N; fi
    if ! count_read "$OUT/plain_doc.py.pulled" '^    """$'; then NOSIG="${NOSIG:+$NOSIG; }closing quotes: $LC_WHY"; CLOSE=0; else CLOSE=$LC_N; fi
    if [ -n "$NOSIG" ]; then
      resn PY-DOCSTRING "a function without a docstring gets the stub at its own indentation with its parameters" "a read failed ($NOSIG), so there is no reading to judge"
    else
      # THE INDENTATION IS PART OF THE ASSERTION, not a detail: the patterns above are anchored to four and eight spaces,
      # so a stub written at the wrong depth fails here rather than being read as "something was inserted".
      res PY-DOCSTRING "a function without a docstring gets the stub at its own indentation with its parameters: the summary line ($SUM), the Args header ($ARGS), 'url: TODO' at eight spaces ($URLN), 'timeout: TODO' at eight spaces ($TON), the closing triple quote at four spaces ($CLOSE), and the body line still there ($MOVED)" \
        "$(stub_ok "$([ "$SUM" -ge 1 ] && echo 1 || echo 0)" "$([ "$ARGS" -ge 1 ] && echo 1 || echo 0)" "$([ "$URLN" -ge 1 ] && echo 1 || echo 0)" "$([ "$TON" -ge 1 ] && echo 1 || echo 0)" "$([ "$MOVED" -ge 1 ] && echo 1 || echo 0)" "$([ "$CLOSE" -ge 1 ] && echo 1 || echo 0)" && echo 1 || echo 0)" \
        "see doc-on.png; pulled bytes: summary $SUM, Args $ARGS, url $URLN, timeout $TON, closing quotes $CLOSE, body line $MOVED"
    fi
  fi
fi

unrun_rows_flush
kill "$LCPID" 2>/dev/null || true
cat "$OUT/results.md"
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # a row cannot stand on a file this run never wrote
. "$(dirname "$0")/lib/exit_tail.inc.sh"      # the end-of-run verdict: 0 for a verdict, 2 for a run that measured nothing
