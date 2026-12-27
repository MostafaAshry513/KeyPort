#!/usr/bin/env bash
# fgsnap_selftest.sh - prove the foreground probe reports on this attempt, in the caller's adb, and only when it was asked.
#
# WHY THIS EXISTS
#   Two properties decide whether every row that waits for the app is measuring anything, and neither is visible on a green
#   run. The first: fgsnap removes the device dump before taking one, so a dump that failed yields NO packages rather than
#   the last screen's - the defect lib/fgsnap.inc.sh was written for, and the one r16_rows.sh's picker row decides a verdict
#   on. The second: the probe runs the adb the CALLER named. Every script here sets ADB=${ADB:-adb} so a box carrying two
#   devices measures the one it was told to; a bare `adb` inside the library probes whichever device adb picked, and the
#   probe then answers about a screen the row never touched. That defect was live in the library until this test existed,
#   while ready.inc.sh's second copy of the same probe had it right.
#
#   No device is needed: the fake adb is a file this test writes, and the property under test is the library's decision.
#
# USAGE
#   bash tools/qa/fgsnap_selftest.sh        exit 0 when every case behaves, 1 when one does not
set -u

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
INC=tools/qa/lib/fgsnap.inc.sh
[ -f "$INC" ] || { echo "fgsnap_selftest: $INC is missing"; exit 2; }

# PAYLOAD kind=synthetic assumption="adb's dumpsys prints one mCurrentFocus line and one topResumedActivity line naming the window in front, uiautomator dump writes the screen to the path given and exec-out cat returns it - this is the adb contract the shipped library calls, not a screen any capture carries"
cat > "$tmp/adb" <<'FAKE'
#!/usr/bin/env bash
st=${FAKE_STATE:?}; printf '%s\n' "$*" >> "$st/calls.log"
# ONE PACKAGE PER ATTEMPT, NOT PER CALL: a probe call reads two dumpsys commands, and a mode that moved the package between
# them would put the launcher in the window line and the app in the activity line of the SAME attempt - which is a screen
# no device produces, and it would let a wait "succeed" on a reading the probe can never actually see.
next_pkg() { # the package this attempt has in front; the slow mode moves it between attempts
  case "${FAKE_MODE:-ok}" in
    slow) n=$(( $(cat "$st/count" 2>/dev/null || echo 0) + 1 )); printf '%s' "$n" > "$st/count"
          if [ "$n" -ge 2 ]; then printf 'app.keyport.ide'; else printf 'com.google.android.apps.nexuslauncher'; fi ;;
    never) printf 'com.google.android.apps.nexuslauncher' ;;
    *)     printf 'app.keyport.ide' ;;
  esac
}
case "${1:-}" in
  shell)
    shift
    case "${1:-}" in
      rm) rm -f "$st/fg.xml"; exit 0 ;;
      dumpsys)
        case "${2:-}" in
          window)   p=$(next_pkg); printf '%s' "$p" > "$st/pkgnow"
                    printf '  mCurrentFocus=Window{a1 u0 %s/KeyPortActivity}\n' "$p" ;;
          activity) p=$(cat "$st/pkgnow" 2>/dev/null || printf 'app.keyport.ide')
                    printf '    topResumedActivity=ActivityRecord{a1 u0 %s/KeyPortActivity t1}\n' "$p" ;;
        esac; exit 0 ;;
      uiautomator)
        case "${FAKE_MODE:-ok}" in dumpfail|stale) exit 0 ;; esac
        printf '<hierarchy><node package="app.keyport.ide"/><node package="com.android.systemui"/><node package="com.google.android.documentsui"/></hierarchy>\n' > "$st/fg.xml"
        exit 0 ;;
    esac ;;
  exec-out) cat "$st/fg.xml" 2>/dev/null; exit 0 ;;
esac
exit 0
FAKE
chmod +x "$tmp/adb"

pass=0; fail=0
probe() { # mode name snippet
  local mode=$1 name=$2 snip=$3
  STATE=$tmp/state-$name; OUT=$tmp/out-$name; mkdir -p "$STATE" "$OUT"
  : > "$STATE/calls.log"
  # every case that cares about a dump starts with a screen already on the device, because that is the state a failed dump
  # reads when nothing removed it
  [ "$mode" = stale ] && printf '<hierarchy><node package="com.example.staleapp"/></hierarchy>\n' > "$STATE/fg.xml"
  FAKE_MODE=$mode FAKE_STATE=$STATE ADB="$tmp/adb" OUT="$OUT" \
    bash -c '. "$1"; shift; eval "$*"' _ "$INC" "$snip" > "$OUT/printed.txt" 2>&1
  rc=$?
  PRINTED=$(cat "$OUT/printed.txt" 2>/dev/null)
  CALLS=$(cat "$STATE/calls.log" 2>/dev/null)
}
check() { # name condition
  if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1));
    echo "     rc=$rc"; echo "     printed=$(printf '%s' "$PRINTED" | head -c 200)"; echo "     calls=$(printf '%s' "$CALLS" | head -c 200)"; fi
}

probe ok full 'fgsnap'
check 'the full probe prints the window in front, the resumed activity, and the packages of the dump it just took' \
  'grep -q "mCurrentFocus=.*app.keyport.ide" <<< "$PRINTED" && grep -q "topResumedActivity=.*app.keyport.ide" <<< "$PRINTED" && grep -q "package=\"app.keyport.ide\"" <<< "$PRINTED" && [ "$(grep -c uiautomator <<< "$CALLS")" = 1 ]'

probe ok focusmode 'fgsnap focus'
check 'focus mode prints the two live lines and never runs the UI dump' \
  'grep -q "mCurrentFocus=.*app.keyport.ide" <<< "$PRINTED" && grep -q "topResumedActivity=.*app.keyport.ide" <<< "$PRINTED" && ! grep -q "package=" <<< "$PRINTED" && [ "$(grep -c uiautomator <<< "$CALLS")" = 0 ]'

probe dumpfail nodump 'fgsnap'
check 'a dump that wrote nothing yields no packages at all, rather than the screen from before it' \
  '! grep -q "package=" <<< "$PRINTED" && grep -q "mCurrentFocus" <<< "$PRINTED"'

# THE REFUSING CASE FOR THE DELETE. A screen is already on the device when the probe runs; the dump fails; the only thing
# that keeps its package out of the output is the `rm -f` that runs first. SABOTAGE=1 makes this case's condition false, so
# mutation_harness.py can prove the file is able to fail.
probe stale stalefile 'fgsnap'
check 'the file a failed dump leaves behind is removed before the dump, so its package is never printed' \
  '[ "${SABOTAGE:-0}" != 1 ] && ! grep -q staleapp <<< "$PRINTED" && [ "$(grep -c uiautomator <<< "$CALLS")" = 1 ]'

probe slow slowwait 'fg_wait app.keyport.ide focus'
check 'the wait returns 0 when the app arrives on a later attempt, and echoes the evidence it saw' \
  '[ "$rc" = 0 ] && grep -q "app.keyport.ide" <<< "$PRINTED" && [ "$(grep -c dumpsys <<< "$CALLS")" = 4 ]'

probe never neverwait 'fg_wait app.keyport.ide focus'
check 'a fragment that never arrives is a 1 after six attempts, with the last evidence echoed and no verdict invented' \
  '[ "${SABOTAGE:-0}" != 1 ] && [ "$rc" = 1 ] && grep -q "nexuslauncher" <<< "$PRINTED" && [ "$(grep -c dumpsys <<< "$CALLS")" = 12 ]'

probe ok adbvar 'fgsnap focus'
check 'the adb is the caller s $ADB: the answer comes from the binary the caller named' \
  'grep -q "mCurrentFocus" <<< "$PRINTED" && [ -s "$STATE/calls.log" ]'

probe ok noadbvar 'env -u ADB fgsnap focus'
check 'and with $ADB unset there is no answer at all, so the line above is the caller s adb and not a bare one' \
  '! grep -q "mCurrentFocus" <<< "$PRINTED" && [ ! -s "$STATE/calls.log" ]'

echo "selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
exit 0
