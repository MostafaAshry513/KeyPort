#!/usr/bin/env bash
# tapt_effect_selftest.sh - a tap that landed is not a screen that changed.
#
# THE CASE THIS PINS. On 2026-12-27 f16_preview_rows' open_md tapped a node that was on screen, tapt returned 0, and the
# screen never moved: ed.xml and tree.xml carried the same md5 twenty-five seconds apart. The row then wrote "did not open
# as a markdown buffer" - the product blamed for the tool. tapt_effect() measures the effect: a dump before, the tap, a
# dump after, and the two compared.
#
# The four cases drive the comparison with a fake texts() that writes whatever the case decides, and a fake tapt() that
# succeeds - because what is under test here is the comparison and its sentences, not the tap. A screen that does not
# change must be an abstention with a sentence naming the node and both dumps; a read that fails must be its own answer,
# never "unchanged".
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
OUT="$TMP"; export OUT
pass=0; fail=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1 (want '$2', got '$3')"; fail=$((fail+1)); fi; }

# shellcheck disable=SC1090
. "$HERE/lib/screen.inc.sh" 2>/dev/null || { echo "FAIL: lib/screen.inc.sh could not be sourced, so nothing was driven"; exit 2; }
# WHAT THE SOURCED LIB CALLS, DEFINED HERE IN ONE LINE EACH. screen.inc.sh's tapt_effect() calls dump_to(), and its
# text_attrs.inc.sh calls res() and resn(). None of the three is what these cases are about, and the libs that own them
# cannot come in either - sourcing them drags their own dependencies, which is how this test went from three findings to
# twenty-eight. So they are defined here as named stubs: lib_closure_check wants the driver's closure to answer for what its
# libs call, and plain_copies wants a reviewed line for a file that defines a row writer's name, which is what the line in
# plain_emitter_copies_baseline.txt is. A stub with no body cannot drift from the thing it stands in for.
dump_to() { :; }   # the certified dump: not driven here, each case writes its own dumps
res()  { :; }      # a row writer: this test writes no row
resn() { :; }      # the NO-SIGNAL writer: same

TAP_EFFECT_WHY=""
MODE=changed
tapt() { texts "$1" >/dev/null; }          # the tap lands; the dump is what the case decides
texts() {                                   # <name> -> writes $OUT/<name>.xml
  case "$MODE" in
    changed)  case "$1" in *-after) printf '<node text="opened"/>\n' > "$OUT/$1.xml" ;; *) printf '<node text="tree"/>\n' > "$OUT/$1.xml" ;; esac ;;
    same)     printf '<node text="tree"/>\n' > "$OUT/$1.xml" ;;
    noafter)  case "$1" in *-after) return 1 ;; *) printf '<node text="tree"/>\n' > "$OUT/$1.xml" ;; esac ;;
  esac
}

# SABOTAGE=1 PUTS THE OLD SHAPE BACK - a tap that returns 0 because the node was on screen, with no look at the screen
# afterwards - so the cases below must go red. A test that has only ever passed is a test nobody knows can fail.
if [ "${SABOTAGE:-0}" = 1 ]; then
  tapt_effect() { tapt "$1" "$2" || return 2; return 0; }
fi

MODE=changed;  tapt_effect tree '^f16c$'; ck "a screen that changed returns 0" "0" "$?"
MODE=same;     tapt_effect tree '^f16c$'; rc=$?; ck "a screen that did not change returns 1" "1" "$rc"
ck "and the sentence names the node" "yes" "$(case "$TAP_EFFECT_WHY" in *"the tap on '^f16c\$' did not change the screen"*) echo yes;; *) echo no;; esac)"
ck "and both dumps" "yes" "$(case "$TAP_EFFECT_WHY" in *tree.xml*"tree-after.xml"*) echo yes;; *) echo no;; esac)"
ck "and says it is the tool, not the product" "yes" "$(case "$TAP_EFFECT_WHY" in *"this is the tool, not the product"*) echo yes;; *) echo no;; esac)"
MODE=noafter;  tapt_effect tree '^f16c$'; rc=$?; ck "a screen that could not be read after the tap returns 2, not 1" "2" "$rc"
ck "and says the read failed rather than that nothing changed" "yes" "$(case "$TAP_EFFECT_WHY" in *"could not be read"*) echo yes;; *) echo no;; esac)"

echo "tapt effect selftest: $((pass+fail)) checks, $pass PASS / $fail FAIL"
[ "$fail" = 0 ]
