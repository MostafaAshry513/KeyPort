# ready.inc.sh - the cold-start race, in one place: "the editor has taken a character, and the document is empty".
#
# WHY THIS IS AN INCLUDE. Run 48569875649's R06 block typed 'left' after a cold start and the editor kept 'ft': the two
# leading characters went nowhere. The same row code on the same APK kept all four in run 48550500642, so the loss is the
# fixture typing before the editor accepted input, not the product dropping keys - but a row cannot say that unless it
# has established the precondition first, and a second copy of this wait in another script is how two scripts drift into
# disagreeing about what "ready" means.
#
# WHAT IT NEEDS FROM THE CALLING SCRIPT: txt (types text), ctrl (a named key combination), status (the dump's "Ln N,
# Col M" line) and adb. Every script that runs rows against the editor defines all four, and `_ready_needs` below stops the
# run at exit 97 - a code no row verdict uses - when one is missing.
#
# tapt IS NOT IN THAT LIST AND THE MEASUREMENT IS WHY: twenty of the scripts that source this file define no tapt and source
# no lib that provides one, so putting it in the contract would stop twenty device runs at 97 to fix two call sites. It is
# called on two paths only - the welcome overlay (:116) and the ANR dialog (:230) - and both handle its absence where they
# use it, which is what an optional helper looks like when the alternative is stopping the twenty.
#
# edready returns 0 once the editor has taken a character AND has been reset to an empty document, 1 when it never did.
# The reset is Ctrl+A then delete; the rows that use this one assert on the buffer they read after it, so a reset that
# did not empty the document shows up in the next read rather than being assumed here.

col() { status "$1" | sed -E 's/.*Col ([0-9]+).*/\1/'; }

# THE CONTRACT ABOVE IS CHECKED AT THE POINT OF USE, NOT ONLY DESCRIBED WHERE IT IS WRITTEN.
# A caller that reaches edready() without txt/ctrl/status gets three "command not found" lines INSIDE a device job, and a
# guard reading that job sees a dead app rather than a broken script - the shape of the 2026-12-14 r07 bug. So the check
# is here, it names every missing name at once, and it exits with a code no row verdict uses (97) so the caller's failure
# cannot be read as a device reading. adb is not in the list on purpose: a missing adb fails loudly on its own, and a
# host-side fixture that sources this file has no adb.
_ready_needs() { # NAME... : the calling script's functions this file calls
  local n missing=""
  for n in "$@"; do
    command -v "$n" >/dev/null 2>&1 || missing="$missing $n"
  done
  [ -z "$missing" ] && return 0
  printf 'ready.inc.sh: SETUP ERROR - edready() was reached by a script that does not define:%s\n' "$missing" >&2
  printf 'ready.inc.sh: the contract at the top of this file is txt (types text), ctrl (a named key combination) and status (the dump'"'"'s "Ln N, Col M" line). A missing one is a bug in the calling script, not a dead app: this run stops here (exit 97) instead of reporting a device failure.\n' >&2
  exit 97
}

# THE WAIT READS A DUMP THIS FILE TOOK, NOT WHATEVER FILE IS ON DISK.
#   The wait used to be `texts boot | grep 'Ln N, Col'`, and `texts` re-runs the dump then reads $OUT/boot.xml whether or
#   not that dump wrote anything: uiautomator leaves the previous file in place when it fails, which is what happens in the
#   second or two after a force-stop. So a failed dump handed back the PREVIOUS screen, and when that screen was the editor
#   from before the restart the wait succeeded on its first pass and reported a cold start that never happened. A host world
#   proves it against the old code: the dump fails from the second call on, and fresh() returns 0 in one iteration with
#   boot.xml still holding the pre-restart status line.
#   THE CERTIFIED READ IS PRIVATE TO THIS FILE, AND DELIBERATELY DOES NOT SOURCE lib/dump.inc.sh. Sourcing it here would
#   redefine `dump` for every member that defines its own before this include - which is most of them - and quietly change
#   what every row in those files reads, riding on a patch about the wait. The certification is the same idea in fifteen
#   lines: delete the device file, empty the local one, run the dump, and require its exit status, a non-empty hierarchy
#   and an mtime no older than the request. A member's own dump() cannot reach it because nothing here calls one.
# THE DUMP THIS FILE NEEDS IS THE TREE'S DUMP, NOT A SECOND COPY OF IT. _fresh_dump carried its own bare
# `uiautomator dump` call: no attempt count, no --compressed fallback, no elapsed time, and a reason that said only
# "the dump command failed (exit 137): " with nothing after the colon. Exit 137 is SIGKILL, and with no output from
# uiautomator the sentence could not tell a killed dump from a timeout - measured on 2026-12-25, where TSW-BEFORE's
# picker dump died that way, the row reported it as "the tap on Documents did not land", and two lanes spent an hour
# looking at a picker that was on screen and correct. lib/dump.inc.sh already answers all of that: it retries, asks for
# --compressed once when uiautomator prints nothing, and names the exit status, the elapsed seconds, the attempt and
# whether the command said anything at all. So this delegates to it, and the freshness proof comes with it.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/dump.inc.sh"
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/fgsnap.inc.sh"   # fg_wait(): the foreground probe _fresh_fg() is, one copy, and it never reads a dump it did not just take

. "$(dirname "${BASH_SOURCE[0]}")/editor_ready.inc.sh"   # screen_state/screen_state_sentence: which screen the cold start died on

_fresh_dump() { # NAME : the screen as this call took it, or non-zero with _FRESH_DUMP_WHY set
  local name=$1
  _FRESH_DUMP_WHY=""
  if dump_to "$name"; then return 0; fi
  # THE REASON IS THE DUMP'S OWN, WORD FOR WORD. It names the exit status and whether uiautomator said anything, which
  # is what separates a kill from a timeout; a caller that needs to say why it could not read the screen quotes this.
  _FRESH_DUMP_WHY="${DUMP_REASON:-the dump failed and gave no reason}"
  return 1
}

# READY_ATTEMPTS is how many probe characters it took before the editor accepted one: 1 on a warm editor, more when the
# cold start is slow, 12 when it never took one. It is set on EVERY call and it is the only thing a caller may read for
# timing - the return value stays 0/1, because qa_features.sh tests it in `if` and `&&` and a helper that starts returning
# a count where its callers test success quietly breaks every one of them. Read it in the same shell: `edready` called
# inside $( ) would lose the assignment, exactly like any other variable set in a subshell.
READY_ATTEMPTS=0

edready() { # cold-start race: retry until the editor really accepts a char, then reset to an empty doc
  _ready_needs txt ctrl status
  local i; READY_ATTEMPTS=0
  for i in $(seq 1 12); do
    READY_ATTEMPTS=$i
    txt "a"
    [ "$(col edr)" = 2 ] && { ctrl a; adb shell input keyevent 67; sleep 0.5; return 0; }
    sleep 1
  done
  return 1
}

# DURATIONS, SO A COLD START'S COST IS A READING AND NOT AN IMPRESSION. A fixture that waits for state still takes
# minutes, and nothing in the ledger said where they went: the same two cold starts cost ~8.4 minutes a run and no cell
# carried a number. ms() is the clock and since() turns a start reading into the "12s.4" a cell can print. Neither
# decides anything - they report - so a row's verdict cannot depend on them.
# A WALL CLOCK CAN STEP AND A DURATION CANNOT. Run 48949307754 read am_start at -553ms on one leg and +172ms on the
# other: date +%s%3N is the host's wall clock, an NTP correction moves it, and a step backwards turns any interval it
# spans into a negative one. /proc/uptime is CLOCK_BOOTTIME - monotonic, and it cannot go backwards, so a duration taken
# from it is a duration. It carries two decimals, so the tenths are scaled to milliseconds here and the cell's numbers
# stay in the same units as before.
# /proc/uptime carries exactly two decimals; the guard is written as a comparison rather than an assumption so that a
# kernel that ever prints one or three is scaled to milliseconds instead of silently off by ten, and so that the scaling
# is a branch a test can invert and watch the unit break.
ms() { local u a b; read -r u _ < /proc/uptime; a=${u%.*}; b=${u#*.}; [ ${#b} -eq 2 ] || b="${b}0"; printf '%d' $(( a * 1000 + 10#${b}0 )); }
since() { local d=$(( $(ms) - ${1:-0} )); printf '%ds.%d' $(( d / 1000 )) $(( (d % 1000) / 100 )); }

# THE WELCOME PANEL IS PART OF THE COLD START, SO ITS DISMISSAL LIVES HERE. It was inline in run_f01_f22.sh and the
# caret arm needs it for the same reason that file does: a row that types into the editor has to know the panel is
# gone first, and it loops on the dump rather than on a sleep. One copy, two callers.
dismiss_welcome() { # $1 = dump name; prints nothing on stdout (the exit code is the answer)
  local n=0
  texts "$1" >/dev/null
  while grep -q "Don.t show this again" "$OUT/$1.xml"; do
    # OVERLAY_UP IS THE CALLER'S SENTENCE AND MOST CALLERS DO NOT SET IT. Before kp-178 the twelve members that now
    # source this file for fresh() carried their own dismiss_welcome and printed the sentence themselves; moving the
    # function into the lib left the sentence behind, so the tap-failure path printed "  (dump s3.xml)" with the reason
    # missing. The default keeps the sentence where a caller has one and supplies it where a caller has none.
    [ $n -ge 3 ] && { echo "  ${OVERLAY_UP:-the welcome overlay did not close after 3 taps, so the editor was never reached} (dump $1)" >&2; return 1; }
    tapt "${1}_w$n" "Don.t show this again" || { echo "  overlay tap failed (dump $1)" >&2; return 1; }
    sleep 2; n=$((n+1)); texts "$1" >/dev/null
  done
  return 0
}

# ---------------------------------------------------------------------------------------------------------------------
# fresh(): THE COLD START, AND IT CAN FAIL.
#
# WHAT WAS WRONG. Every row script carried its own copy, and every copy ended with `sleep 1` - so the function returned 0
# whether the editor appeared on the first iteration or never appeared at all. A caller could not tell "the app was ready"
# from "the app never became ready", and the row then measured a screen that was never ready: a cold-start failure became a
# product FAIL, or a PASS on whatever happened to be on screen. Proven host-side before this change: with the loop cut to
# three iterations and a stub that never shows the status bar, fresh() returned 0 after 6s, the same as a warm start.
#
# THE SHAPE NOW. The wait is bounded by the clock, not by an iteration count, because an iteration is a uiautomator dump
# and a dump on a 12 MB tab takes longer than the sleep it sits next to - the same "30" meant ~60s on an empty editor and
# minutes on a large file. It returns 1 when it exhausts, and it sets three readings the caller can print:
#   FRESH_SECONDS     how long the cold start took, to a tenth
#   FRESH_ITERATIONS  how many dumps it took
#   FRESH_FAILED      the sentence to use when it gave up, empty when it did not. lib/row_cells.inc.sh turns that sentence
#                     into NO-SIGNAL for every row emitted after a failed cold start, so a caller that ignores the return
#                     value cannot write a verdict about a screen that never arrived.
# THE COLD START IS FIVE STEPS AND EVERY ONE IS TIMED FROM ONE ORIGIN. The block printed ONE number for force-stop, pm
# clear, storage_grant, am start and the boot loop, so an outlier could not be attributed to any of them (TFRESH read
# 373.3s on 48741330878 against 8.2s, 8.2s and 5.8s on three other runs) and a step added later would be invisible in
# the total. Each step closes when it ends, so nothing in the chain is untimed: a command inserted between two fresh_step
# calls lands in the next step's bucket, the split then misses the total, and cold_start_split.py reds it instead of
# hiding it. The parts are checked against the number the cell prints beside them, within a stated tolerance.
fresh_steps_begin() { FRESH_T0=$(ms); FRESH_STEPS=""; FRESH_LAST=$FRESH_T0; FRESH_SPLIT=""; FRESH_SPLIT_WHY=""; FRESH_MS=""; }
# SAID BEFORE THE STEP, NOT AFTER IT, BECAUSE A STEP THAT KILLS THE SHELL NEVER PRINTS AFTER.
# run 51932400213's land_keyboard_flow.sh job died with SIGSEGV between the fixture push and the first boot.xml: the
# artifact carries fixture-on-device.txt and no boot.xml, results.md holds only its header, and the log says nothing
# between "1 file pushed" and "Segmentation fault (core dumped)". fresh_step records a timing for each step but prints
# none, so four silent adb calls and one dump are indistinguishable from outside - a crash and a hang and a slow step
# all read the same. This prints the name first, so the last line of a dead run names the step it died in.
fresh_begin() { printf 'fresh: %s ...\n' "${1:-?}" >&2; }
fresh_step() { # $1 = the name of the step that just ended
  local now; now=$(ms)
  FRESH_STEPS="${FRESH_STEPS}${FRESH_STEPS:+ }$1=$(( now - FRESH_LAST ))"
  FRESH_LAST=$now
}
fresh_steps_end() { FRESH_MS=$(( $(ms) - FRESH_T0 )); }
fresh_split_check() { # $1 = the total the cell will print, in ms: sets FRESH_SPLIT (the clause) and FRESH_SPLIT_WHY
  FRESH_SPLIT=$(python3 "$(dirname "${BASH_SOURCE[0]}")/../cold_start_split.py" --total-ms "${1:-0}" \
    --tolerance "${FRESH_TOLERANCE:-50}" --steps "${FRESH_STEPS:-}") || FRESH_SPLIT="NOSIGNAL|sum|the split helper did not run"
  FRESH_SPLIT_WHY=""
  case "$FRESH_SPLIT" in
    NOSIGNAL\|*) local rest=${FRESH_SPLIT#NOSIGNAL|}; FRESH_SPLIT_WHY=${rest%%|*}; FRESH_SPLIT=${rest#*|} ;;
  esac
}

# TWO THINGS A MEMBER'S OWN COLD START HAD THAT THIS ONE DID NOT, BOTH OPT-IN SO NO MEMBER CHANGES BEHAVIOUR.
#   READY_FG=<fragment>  require the app to be the FOREGROUND window before the wait can succeed. fold_rows.sh measured
#                        this: the editor's status line can be in a dump of a screen the launcher's ANR dialog is covering,
#                        and a row that then types into it types into the dialog.
#   READY_PATTERN=<ere>  what counts as a ready screen. Defaults to this library's own alternation, `Ln [0-9]+, Col|Welcome`;
#                        a member whose cold start clears the app first sets `Ln [0-9]+, Col`, because a cleared app sits on
#                        Welcome and the wider predicate would satisfy the wait on the very screen the clear produced -
#                        inheriting a wider readiness test because it was already in the library is how a conversion stops
#                        being a conversion.
#   READY_ANR_RETRY=1    when an ANR dialog was seen during the wait and the wait still ran out, force-stop, start again
#                        and give it one more window with its own dump name. fold_rows.sh had exactly this retry; a single
#                        window is what made its rows return 0 on a cold start that never arrived.
# Both are read from the environment at call time, so a member opts in with one line and nothing else moves.
# THE FOREGROUND PROBE IS THE LIBRARY'S, NOT A SECOND BODY OF IT. This function was a copy of fg_wait with the UI dump
# removed, which is what fg_wait's `focus` mode is now: the same two dumpsys lines, read live on every attempt, no file to
# be stale from. The copy used $A=${ADB:-adb} and the library used a bare `adb` - the one difference between them was a
# defect in the library, fixed there rather than preserved here. What stays is the name, because READY_FG's two call sites
# below and the scripts that read this file's contract call it.
_fresh_fg() { # $1 = the fragment that has to be in the foreground; echoes the evidence
  fg_wait "$1" focus
}

fresh() { # [clear] : force-stop (and optionally clear data), start, wait for the editor, bounded by time
  local pat=${READY_PATTERN:-Ln [0-9]+, Col|Welcome}
  local deadline=$(( $(date +%s) + ${FRESH_TIMEOUT:-90} )) i=0
  FRESH_SECONDS=0; FRESH_ITERATIONS=0; FRESH_FAILED=""
  local t0=$(date +%s)
  fresh_steps_begin
  fresh_begin force-stop
  adb shell am force-stop "$PKG"; fresh_step force-stop
  [ "${1:-}" = clear ] && { fresh_begin clear; adb shell pm clear "$PKG" >/dev/null; sleep 1; }   # the pause some members had between clear and start
  fresh_step clear
  command -v storage_grant >/dev/null 2>&1 && { fresh_begin storage_grant; storage_grant >/dev/null; }   # a clear revokes it, the picker needs it
  fresh_step storage_grant
  fresh_begin am_start
  adb shell am start -n "$PKG/.MainActivity" >/dev/null; fresh_step am_start
  local anr=0
  while [ "$(date +%s)" -lt "$deadline" ]; do
    i=$((i+1))
    sleep 1
    # THE LOOP PRINTS ONCE, not once per second: the first dump is the step a crash here would be inside, and ninety
    # identical lines would bury it.
    [ "$i" -eq 1 ] && fresh_begin "boot dump (iteration 1 of up to ${FRESH_TIMEOUT:-90})"
    if _fresh_dump boot && grep -qE "$pat" "${OUT:-}/boot.xml" 2>/dev/null \
       && { [ -z "${READY_FG:-}" ] || _fresh_fg "$READY_FG" >/dev/null; }; then
      FRESH_ITERATIONS=$i; FRESH_SECONDS=$(( $(date +%s) - t0 ))
      sleep 1
      fresh_step boot; fresh_steps_end
      return 0
    fi
    if [ -s "${OUT:-}/boot.xml" ] && grep -q "isn't responding\|has stopped" "$OUT/boot.xml"; then
      anr=1
      # WAIT FIRST AND OK SECOND, NEVER CLOSE APP. This line was 'Wait|Close app|OK', and a tap helper presses whichever
      # node the dump lists first: when that node is Close app the app under test is killed inside the cold start, its pid
      # changes, and every tap the leg derives from a dump taken before the kill lands on nothing - the rows then report
      # the product's behaviour on a screen the product never drew. lib/anr.inc.sh has forbidden it in its own words since
      # 2026-12-08 ("dismisses one by its Wait button only (never Close app - that kills the run)"). This is the one copy
      # of the idiom inside the library every leg shares, so this line could do it on all 67 scripts that call fresh().
      # OK STAYS, BECAUSE OK IS NOT CLOSE APP: it dismisses a dialog without killing anything, and on an image whose crash
      # dialog offers OK instead of Wait it is the only way out that does not take the app with it. On a dialog that offers
      # only Close app nothing is tapped and the dialog stays, so the cold start ends by its clock and the rows after it
      # report NO-SIGNAL naming the cold start - which is the honest reading, and not a verdict on an app killed here.
      # A MISSING tapt IS SAID, NOT SWALLOWED. The `2>&1` here discarded "tapt: command not found", so a driver without the
      # helper skipped the ANR dismissal and the rows after it reported the dialog as a product state. It is still optional
      # (see the header), so this does not stop the run - it says which script owes the helper, once, on stderr.
      tapt anr '^Wait$|^OK$' >/dev/null 2>&1
      if [ "$?" = 127 ]; then
        printf 'ready.inc.sh: harness: %s does not define tapt(), so the ANR dialog was not dismissed; the rows after this one read a dialog as a product state\n' "$(basename "$0")" >&2
      fi
      adb shell am start -n "$PKG/.MainActivity" >/dev/null
    fi
  done
  # THE SECOND WINDOW AFTER AN ANR. A dialog that took the foreground once can take it again, and one window is then a
  # cold start reported as never arriving; this is fold_rows.sh's retry, in the one place, behind its own switch.
  if [ "$anr" = 1 ] && [ "${READY_ANR_RETRY:-0}" = 1 ]; then
    adb shell am force-stop "$PKG"; sleep 1
    adb shell am start -n "$PKG/.MainActivity" >/dev/null
    local d2=$(( $(date +%s) + ${FRESH_TIMEOUT:-90} ))
    while [ "$(date +%s)" -lt "$d2" ]; do
      i=$((i+1))
      sleep 1
      if _fresh_dump boot2 && grep -qE "$pat" "${OUT:-}/boot2.xml" 2>/dev/null \
         && { [ -z "${READY_FG:-}" ] || _fresh_fg "$READY_FG" >/dev/null; }; then
        FRESH_ITERATIONS=$i; FRESH_SECONDS=$(( $(date +%s) - t0 ))
        FRESH_ANR_RETRY=1
        sleep 1
        fresh_step boot; fresh_steps_end
        return 0
      fi
    done
  fi
  FRESH_ITERATIONS=$i; FRESH_SECONDS=$(( $(date +%s) - t0 ))
  fresh_step boot; fresh_steps_end
  # WHY THE WAIT ENDED, IN THE DUMP'S OWN WORDS WHEN THE DUMP IS THE PROBLEM. "no reading of the feature" is true of a
  # screen that never arrived; it is not true of a dump that could not be taken, and the difference is what a reader needs.
  local why="${_FRESH_DUMP_WHY:-}"
  if [ -n "$why" ]; then
    FRESH_FAILED="no dump could be certified in ${FRESH_SECONDS}s over $i attempt(s), so this row has no reading of the feature: $why"
  else
    # AND WHICH SCREEN IT WAS, BECAUSE THE ROW IS NOT THE THING THAT FAILED. "the app never reached the editor" points at
    # the row; "the welcome overlay was still up" points at the first-run setup the harness never did, which is a fact the
    # dumps already carry. lib/editor_ready.inc.sh classifies the last dump and supplies the clause.
    local st; st=$(screen_state "${OUT:-}/boot.xml" 2>/dev/null || echo unknown)
    FRESH_FAILED="the app never reached the editor in ${FRESH_SECONDS}s over $i dump(s) - $(screen_state_sentence "${st:-unknown}") - so this row has no reading of the feature"
  fi
  return 1
}
