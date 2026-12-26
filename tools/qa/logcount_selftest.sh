#!/usr/bin/env bash
# Control for logcount's mark requirement. Usage: logcount_selftest.sh
#   VIOLATION=1 also proves a forgotten mark is caught; SABOTAGE=1 makes the static check blind, which must turn the
#   violation case red - that is what shows this selftest can see its own subject.
#
# The bug this guards: a count taken over the whole capture instead of from a mark passes on a line an earlier phase
# wrote, so the row stops seeing its own subject and goes quietly green - worse than the red it replaced. The refusal
# is the runtime half; the static check is the half that catches a future block written without a mark, before any
# device run.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
P=0; F=0
ck() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "  ok   $1"; else F=$((F+1)); echo "  FAIL $1 (want '$2', got '$3')"; fi; }
TMP=$(mktemp -d); OUT=$TMP; export OUT
printf 'a\nlink ok\nb\n' > "$TMP/logcat-full.txt"
. "$HERE/lib/logcount.inc.sh"
M=$(logmark)
printf 'link ok\n' >> "$TMP/logcat-full.txt"

ck "the whole capture counts both lines"          2 "$(logcount_whole 'link ok')"
ck "since the mark counts only the new line"      1 "$(logcount 'link ok' "$M")"
ck "no mark refuses instead of counting the file" REFUSED "$(logcount 'link ok')"
ck "an empty mark refuses"                        REFUSED "$(logcount 'link ok' '')"
ck "a missing pattern refuses"                    REFUSED "$(logcount_whole '')"
ck "a mark past the end counts nothing"           0 "$(logcount 'link ok' 999)"

# TELLING A ZERO FROM A FAILED READ. SABOTAGE=1 puts the old shape back - the failure swallowed and the value defaulted to
# 0 - and the unreadable case below must then go red, which is what shows these cases can fail.
if [ "${SABOTAGE:-0}" = 1 ]; then
  dev_bytes() { LC_WHY=""; LC_N=$(${ADB:-adb} shell "wc -c < '$1'" 2>/dev/null | tr -dc '0-9'); LC_N=${LC_N:-0}; return 0; }
  count_read() { LC_WHY=""; LC_N=$(grep -c -- "$2" "$1" 2>/dev/null || true); LC_N=${LC_N:-0}; return 0; }
  count_occurrences() { LC_WHY=""; LC_N=$(grep -o -- "$2" "$1" 2>/dev/null | wc -l | tr -d ' '); LC_N=${LC_N:-0}; return 0; }
  logcount_capture() { LC_WHY=""; LC_N=$(grep -c -- "$1" "$OUT/logcat-full.txt" 2>/dev/null || true); LC_N=${LC_N:-0}; return 0; }
fi
if logcount_capture 'link ok' -; then ck "a whole-capture count that succeeded" 2 "$LC_N"; else ck "a whole-capture count that succeeded" "rc0" "rc1: $LC_WHY"; fi
ck "and it carries no reason" "" "$LC_WHY"
if logcount_capture 'nothing here' -; then ck "a successful read that selected nothing is a zero" 0 "$LC_N"; else ck "a successful read that selected nothing is a zero" "rc0" "rc1"; fi
ck "and still carries no reason" "" "$LC_WHY"
if logcount_capture 'link ok' "$M"; then ck "a marked count reads only the window" 1 "$LC_N"; else ck "a marked count reads only the window" "rc0" "rc1: $LC_WHY"; fi
mkdir -p "$TMP/closed"
if OUT="$TMP/gone" logcount_capture 'link ok' -; then ck "a capture that is not there is a failed read" "rc1" "rc0 (LC_N=$LC_N)"; else ck "a capture that is not there is a failed read" "rc1" "rc1"; fi
OUT=$TMP
if logcount_capture 'link ok' 'x'; then ck "a mark that is not a number is refused" "rc1" "rc0"; else ck "a mark that is not a number is refused" "rc1" "rc1"; fi

# THE FOUR STATES OF A FILE READ. SABOTAGE=1 (above) shadows count_read and count_occurrences with the shape they replace -
# the failure swallowed and the value defaulted to 0 - so the "not a zero" cases below must then go red.
printf 'Paused at line 5\n' > "$TMP/dump.xml"
: > "$TMP/empty.xml"
if count_read "$TMP/dump.xml" 'Paused at line 5'; then ck "a dump that says the thing counts it" 1 "$LC_N"; else ck "a dump that says the thing counts it" "rc0" "rc1: $LC_WHY"; fi
if count_read "$TMP/dump.xml" 'Paused at line 9'; then ck "a dump that does not say it is a zero" 0 "$LC_N"; else ck "a dump that does not say it is a zero" "rc0" "rc1"; fi
ck "and the successful zero carries no reason" "" "$LC_WHY"
if count_read "$TMP/never-written.xml" 'Paused'; then ck "a dump that was never written is not a zero" "rc1" "rc0 (LC_N=$LC_N)"; else ck "a dump that was never written is not a zero" "rc1" "rc1"; fi
ck "and it says never written" "never written" "$(printf %s "$LC_WHY" | grep -o 'never written')"
if count_read "$TMP/empty.xml" 'Paused'; then ck "a dump written and empty is not a zero" "rc1" "rc0 (LC_N=$LC_N)"; else ck "a dump written and empty is not a zero" "rc1" "rc1"; fi
ck "and it says empty" "empty" "$(printf %s "$LC_WHY" | grep -o 'empty' | head -1)"
printf '<node text="a"/><node text="a"/>\n' > "$TMP/two.xml"
if count_occurrences "$TMP/two.xml" 'text="a"'; then ck "occurrences count both nodes on one line" 2 "$LC_N"; else ck "occurrences count both nodes on one line" "rc0" "rc1: $LC_WHY"; fi
if count_occurrences "$TMP/never-written.xml" 'x'; then ck "an occurrence count on a missing dump is not a zero" "rc1" "rc0 (LC_N=$LC_N)"; else ck "an occurrence count on a missing dump is not a zero" "rc1" "rc1"; fi
if count_occurrences "$TMP/empty.xml" 'x'; then ck "an occurrence count on an empty dump is not a zero" "rc1" "rc0"; else ck "an occurrence count on an empty dump is not a zero" "rc1" "rc1"; fi

# THE EMPTY-FILE CHOICE IS MADE AT THE CALL SITE, IN WORDS. A caller whose subject can legitimately be empty says so with
# --empty-is-zero; the default still refuses, because a dump that was never written is not a reading of zero. SABOTAGE=1's
# count_read ignores the flag - it takes the first argument as the file - so the "never written" case below goes red there,
# which is what shows these cases can fail.
if count_read --empty-is-zero "$TMP/empty.xml" 'Paused'; then ck "an empty file read with --empty-is-zero is a zero" 0 "$LC_N"; else ck "an empty file read with --empty-is-zero is a zero" "rc0" "rc1: $LC_WHY"; fi
ck "and that zero carries no reason" "" "$LC_WHY"
if count_read --empty-is-zero "$TMP/never-written.xml" 'Paused'; then ck "a file that was never written is still not a zero, flag or not" "rc1" "rc0 (LC_N=$LC_N)"; else ck "a file that was never written is still not a zero, flag or not" "rc1" "rc1"; fi
if count_occurrences --empty-is-zero "$TMP/empty.xml" 'x'; then ck "an occurrence count on an empty file with the flag is a zero" 0 "$LC_N"; else ck "an occurrence count on an empty file with the flag is a zero" "rc0" "rc1: $LC_WHY"; fi
if count_read --empty-is-zero "$TMP/dump.xml" 'Paused at line 5'; then ck "the flag does not stop a real count" 1 "$LC_N"; else ck "the flag does not stop a real count" "rc0" "rc1: $LC_WHY"; fi

# A DEVICE BYTE COUNT, WITH A FAKE ADB. The three failures the shell used to collapse into 0 are each a case, and the
# success case keeps the reader from passing by refusing everything.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/adb" <<'FAKEADB'
#!/usr/bin/env bash
case "${FAKE_ADB:-ok}" in
  ok)   printf '1234\n' ;;
  fail) echo "error: device offline" >&2; exit 1 ;;
  none) printf '\n' ;;
esac
FAKEADB
chmod +x "$TMP/bin/adb"
_save_adb=${ADB:-}; ADB="$TMP/bin/adb"; export FAKE_ADB
FAKE_ADB=ok
if dev_bytes /sdcard/x; then ck "a device byte count that answered" 1234 "$LC_N"; else ck "a device byte count that answered" "rc0" "rc1: $LC_WHY"; fi
ck "and it carries no reason" "" "$LC_WHY"
FAKE_ADB=fail
if dev_bytes /sdcard/x; then ck "adb failing is not a zero-byte file" "rc1" "rc0 (LC_N=$LC_N)"; else ck "adb failing is not a zero-byte file" "rc1" "rc1"; fi
ck "and it names adb" "adb exit" "$(printf %s "$LC_WHY" | grep -o 'adb exit')"
FAKE_ADB=none
if dev_bytes /sdcard/x; then ck "no byte count coming back is not a zero-byte file" "rc1" "rc0 (LC_N=$LC_N)"; else ck "no byte count coming back is not a zero-byte file" "rc1" "rc1"; fi
ck "and it says the file could not be measured" "could not be measured" "$(printf %s "$LC_WHY" | grep -o 'could not be measured')"
ADB=$_save_adb

# STATIC: every `$(logcount ...)` call site in every script that sources the lib must pass a mark. This is the half
# that reds a future LINK block written without one; the runtime refusal only fires once it is on a device.
static_check() { # <dir>: print "file:line:call" for each call site that passes no mark
  local d=$1 f hit call inner stripped ntok
  for f in "$d"/*.sh; do
    [ -f "$f" ] || continue
    # the selftest carries the violation fixture as text, so it is not a row script and not a call site
    case "$(basename "$f")" in *_selftest.sh) continue ;; esac
    grep -q 'logcount\.inc\.sh' "$f" || continue
    while IFS= read -r hit; do
      call=$(printf '%s' "$hit" | grep -oE '\$\(logcount[^)]*\)' | head -1)
      inner=$(printf '%s' "$call" | sed -E 's/^\$\(logcount[[:space:]]+//; s/\)$//')
      # every quoted string becomes one token, so the argument count survives a pattern with spaces in it
      stripped=$(printf '%s' "$inner" | sed -E "s/'[^']*'/Q/g; s/\"[^\"]*\"/Q/g")
      ntok=$(printf '%s' "$stripped" | wc -w | tr -d ' ')
      [ "${ntok:-0}" -ge 2 ] || printf '%s:%s\n' "$(basename "$f")" "$hit"
    done < <(grep -nE '\$\(logcount[[:space:]]' "$f")
  done
}
if [ "${SABOTAGE:-0}" = 1 ]; then echo "SABOTAGE=1: the static check is blind"; static_check() { :; }; fi

ck "every logcount call site in the tree passes a mark" "" "$(static_check "$HERE")"
if [ "${VIOLATION:-0}" = 1 ]; then
  mkdir -p "$TMP/tree"; cp "$HERE/qa_touch.sh" "$TMP/tree/qa_touch.sh"
  printf 'LK9=$(logcount "link-violation ok")\n' >> "$TMP/tree/qa_touch.sh"
  ck "a call site that forgets the mark is caught" 1 "$(static_check "$TMP/tree" | grep -c 'link-violation ok')"
fi
rm -rf "$TMP"
echo "logcount_selftest: $((P+F)) checks, $P PASS / $F FAIL"
[ "$F" = 0 ]
