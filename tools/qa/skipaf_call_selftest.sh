#!/usr/bin/env bash
# skipaf_call_selftest.sh - every script that sources lib/skipaf.inc.sh must CALL skipaf.
#
# WHY THIS EXISTS. lib/skipaf.inc.sh was written for the app's "Allow all files access?" prompt and then called from
# nowhere: tablet_rows, qa_touch and gap_rows all sourced it, took a dump through the dialog and read the dialog as if it
# were the tree. A sourced helper that nobody calls is invisible - the include reads as intent, and the row passes on a
# screen it never measured. This test asks the only question that matters: is there a live call, on a line that is not a
# comment, in every file that claims the helper?
#
# NO DEVICE. It reads files and greps them. A fourth call site added later is covered without anyone editing this test,
# because the population is every file that sources the include.
#
# Usage: skipaf_call_selftest.sh [TOOLS_QA_DIR]        (default: the directory this script lives in)
#        SABOTAGE=1 skipaf_call_selftest.sh           prove the check reds on a copy with one call commented out
set -u

ROOT=${1:-$(cd "$(dirname "$0")" && pwd)}
SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")

# a live call: the first non-space character is not '#', the line is not the include, and skipaf appears as a word
live_call_line() {
  awk '
    /^[[:space:]]*#/ { next }
    /skipaf\.inc\.sh/ { next }
    /(^|[^[:alnum:]_])skipaf([^[:alnum:]_]|$)/ { print NR; exit }
  ' "$1"
}
# a call that is only in a comment, so the failure can say which shape it found
commented_call_line() {
  awk '
    /^[[:space:]]*#/ && /(^|[^[:alnum:]_])skipaf([^[:alnum:]_]|$)/ && !/skipaf\.inc\.sh/ { print NR; exit }
  ' "$1"
}
include_line() {
  awk '/^[[:space:]]*\./ && /skipaf\.inc\.sh/ { print NR; exit }' "$1"
}

check_dir() { # $1 = tools/qa dir -> prints one line per file, returns 0 only when every file passes
  local dir=$1 bad=0 seen=0 f inc live cmt
  for f in "$dir"/*.sh; do
    [ -f "$f" ] || continue
    [ "$(basename "$f")" = "$(basename "$SELF")" ] && continue   # this test is not its own subject
    inc=$(include_line "$f"); live=$(live_call_line "$f"); cmt=$(commented_call_line "$f")
    # THE POPULATION IS THE FILES THAT SOURCE THE INCLUDE. A script that defines its own skipaf() is a different
    # subject - term_newroot_explicit.sh and term_notice_ungranted.sh carry a local copy on purpose - so it is only
    # flagged when it calls skipaf with neither the include nor a local definition to answer for it.
    if [ -z "$inc" ]; then
      if [ -n "$live" ] && ! grep -qE '^[[:space:]]*skipaf[[:space:]]*\(\)' "$f"; then
        echo "FAIL $(basename "$f"): calls skipaf at line $live but neither sources lib/skipaf.inc.sh nor defines it"
        seen=$((seen + 1)); bad=$((bad + 1))
      fi
      continue
    fi
    seen=$((seen + 1))
    if [ -n "$live" ]; then
      echo "PASS $(basename "$f"): live skipaf call at line $live"
      continue
    fi
    if [ -n "$cmt" ]; then
      echo "FAIL $(basename "$f"): the only skipaf call is commented out at line $cmt"
    else
      echo "FAIL $(basename "$f"): sources lib/skipaf.inc.sh (line $inc) but never calls skipaf"
    fi
    bad=$((bad + 1))
  done
  # A TREE WHERE NOBODY SOURCES THE INCLUDE MEASURED NOTHING. "0 file(s) checked, 0 failing" is the same sentence a
  # passing tree prints, and it is the shape this session keeps finding: an instrument that read nothing and reported
  # clean. If the include is gone from every script, that is a finding about the harness, not a green.
  if [ "$seen" -eq 0 ]; then
    echo "FAIL $dir: no file in this directory sources lib/skipaf.inc.sh, so the population is empty and this check measured nothing"
    return 1
  fi
  echo "skipaf call selftest: $seen file(s) checked, $bad failing, dir $dir"
  [ "$bad" -eq 0 ]
}

if [ "${SABOTAGE:-0}" = 1 ]; then
  # THE CHECK MUST RED ON THE SHAPE IT EXISTS FOR. Copy the tree, comment out one live call, and require a refusal.
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  cp -a "$ROOT/." "$TMP/" 2>/dev/null
  victim=""; vline=""
  for f in "$TMP"/*.sh; do
    [ -f "$f" ] || continue
    l=$(live_call_line "$f")
    [ -n "$l" ] && { victim=$f; vline=$l; break; }
  done
  if [ -z "$victim" ]; then echo "SABOTAGE: no live call to comment out - the population is empty, so this proves nothing"; exit 2; fi
  awk -v n="$vline" 'NR==n { print "  # " $0; next } { print }' "$victim" > "$victim.tmp" && mv "$victim.tmp" "$victim"
  echo "SABOTAGE: commented out the call at $(basename "$victim") line $vline"
  # SABOTAGE=0 for the child: the flag is in the environment, and a child that inherits it recurses into sabotage
  # mode instead of checking the copy - measured here, it printed one "SABOTAGE" block per file.
  out=$(SABOTAGE=0 bash "$SELF" "$TMP" 2>&1); rc=$?
  printf '%s\n' "$out"
  # THE EXIT CODE IS INVERTED ON PURPOSE, AND host_all.py IS WHY. It reads every sabotage arm as
  #   SABOTAGE=1 bash x && exit 1 || true
  # so a sabotage run that exits 0 is the gate's error, not its pass: the arm is expected to FAIL here, and `|| true`
  # turns that failure into the gate's success. ux1_welcome_selftest.sh is the shape this tree already uses - the
  # sabotage arm reds, and the caller reads the red as the proof. So: red child => SABOTAGE OK and exit 1; green child
  # => SABOTAGE FAILED and exit 0.
  if [ "$rc" -eq 0 ]; then
    echo "SABOTAGE FAILED: the check stayed green on a tree whose call was commented out"
    exit 0
  fi
  echo "SABOTAGE OK: the check went red (rc=$rc) on the commented-out call"
  exit 1
fi

check_dir "$ROOT"
