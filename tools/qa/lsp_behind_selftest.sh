#!/usr/bin/env bash
# lsp_behind_selftest.sh - the LSP-BEHIND decision, measured on fixtures (main's code-only backlog, item 4).
#
# Five cases, so a decision that always answers PASS cannot pass:
#   1. behind logged and the bar says so          -> PASS
#   2. behind logged and the bar is silent        -> FAIL, naming the bar text
#   3. a capture with no op=diags line            -> ABSTAIN (the state was never exercised)
#   4. every push level with the buffer           -> ABSTAIN (the marker had nothing to say)
#   5. an unreadable capture                      -> ABSTAIN (not a verdict about the product)
. "$(cd "$(dirname "$0")" && pwd)/lib/lsp_behind.inc.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'I/KeyPort: op=diags result=behind published=3 sent=4\n' > "$T/behind.txt"
printf 'I/KeyPort: op=diags result=ok published=4 sent=4\n' > "$T/level.txt"
printf 'I/KeyPort: something else entirely\n' > "$T/none.txt"
pass=0; fail=0
chk() { # name expected actual
  if [ "$2" = "$3" ]; then pass=$((pass+1)); printf '  ok   %s\n' "$1"
  else fail=$((fail+1)); printf '  FAIL %s (expected %s, got %s)\n' "$1" "$2" "$3"; fi
}
chk "behind logged and the bar says so" "PASS" "$(lsp_behind_verdict "$T/behind.txt" '2 problems (server behind)')"
chk "behind logged and the bar is silent" "FAIL" "$(lsp_behind_verdict "$T/behind.txt" '2 problems' | cut -d' ' -f1)"
chk "no op=diags line at all" "ABSTAIN" "$(lsp_behind_verdict "$T/none.txt" '2 problems (server behind)' | cut -d' ' -f1)"
chk "every push level with the buffer" "ABSTAIN" "$(lsp_behind_verdict "$T/level.txt" '2 problems (server behind)' | cut -d' ' -f1)"
chk "an unreadable capture" "ABSTAIN" "$(lsp_behind_verdict "$T/missing.txt" 'anything' | cut -d' ' -f1)"
printf 'lsp behind selftest: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
