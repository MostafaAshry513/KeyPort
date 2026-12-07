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
