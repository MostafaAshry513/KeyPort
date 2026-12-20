#!/usr/bin/env bash
# No device needed. Checks the two R09 predicates in replace_bytes_rows.sh against the file shapes they must tell
# apart: the correct transform, a transform that rewrites line endings on its way through, and a write that changes
# nothing but touches the file anyway. Usage: replace_bytes_selftest.sh
set -u
F=${1:-/tmp/r09-self}; rm -rf "$F"; mkdir -p "$F"
P=0; BAD=0
# SABOTAGE=1 MAKES ONE CASE'S EXPECTATION WRONG, so mutation_harness.py can prove this file is able to fail. The gate's
# self-tests-can-fail job named this file as the one subject of 109 that could not be made to fail: "no sabotage switch:
# this self-test has no case that can be flipped". A self-test nothing can red is a self-test whose PASS is a constant.
SAB=0; [ "${SABOTAGE:-0}" = 1 ] && SAB=1
want1() { [ "$SAB" = 1 ] && echo 0 || echo 1; }
ok() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else BAD=1; echo "FAIL $1: want <$2> got <$3>"; fi; }
printf 'alpha = 1\r\nbeta = hello 2\r\ngamma = 3\r\n' > "$F/orig.py"
sed 's/hello/HOLA/' "$F/orig.py" > "$F/expect.py"
# bytesMatch: the predicate the row uses - the pulled file must equal the expected transform exactly.
bytesMatch() { cmp -s "$F/expect.py" "$1" && echo 1 || echo 0; }
crlfIntact() { local n c; n=$(wc -l < "$1" | tr -d ' '); c=$(grep -c $'\r$' "$1" 2>/dev/null || echo 0); [ "$n" = "$c" ] && echo 1 || echo 0; }

# 1. the right outcome
cp "$F/expect.py" "$F/good.py"
ok "correct transform matches"      "$(want1)" "$(bytesMatch "$F/good.py")"
ok "correct transform keeps CRLF"   1 "$(crlfIntact "$F/good.py")"
# 2. the failure this row exists for: same text, line endings rewritten to LF
tr -d '\r' < "$F/expect.py" > "$F/lf.py"
ok "LF rewrite is caught by bytes"  0 "$(bytesMatch "$F/lf.py")"
ok "LF rewrite is caught by CRLF"   0 "$(crlfIntact "$F/lf.py")"
# 3. the other shape: the token replaced but a byte added at the end
cp "$F/expect.py" "$F/extra.py"; printf 'x' >> "$F/extra.py"
ok "trailing byte is caught"        0 "$(bytesMatch "$F/extra.py")"
# 4. and the no-match predicate: same bytes must read as untouched, one changed byte must not
cp "$F/orig.py" "$F/nm-before.py"; cp "$F/orig.py" "$F/nm-after.py"
ok "untouched file reads unchanged" 1 "$([ "$(sha256sum "$F/nm-before.py" | cut -d' ' -f1)" = "$(sha256sum "$F/nm-after.py" | cut -d' ' -f1)" ] && echo 1 || echo 0)"
printf '\r' >> "$F/nm-after.py"
ok "a rewritten ending reads changed" 0 "$([ "$(sha256sum "$F/nm-before.py" | cut -d' ' -f1)" = "$(sha256sum "$F/nm-after.py" | cut -d' ' -f1)" ] && echo 1 || echo 0)"
# 5. the multi-file predicate: two files must change, a third must not. It has to go red for a build that rewrites
# only the open file, and for one that touches a file the search never matched.
printf 'a = token 1\nb = 2\n' > "$F/m1.py"; sed 's/token/TOK/' "$F/m1.py" > "$F/m1e.py"
printf 'c = 3\nd = token 4\n' > "$F/m2.py"; sed 's/token/TOK/' "$F/m2.py" > "$F/m2e.py"
printf 'e = 5\nf = 6\n' > "$F/m3.py"
multi() { cmp -s "$F/m1e.py" "$1" && cmp -s "$F/m2e.py" "$2" && cmp -s "$F/m3.py" "$3" && echo 1 || echo 0; }
cp "$F/m1e.py" "$F/a1.py"; cp "$F/m2e.py" "$F/a2.py"; cp "$F/m3.py" "$F/a3.py"
ok "both matched files changed, third untouched" 1 "$(multi "$F/a1.py" "$F/a2.py" "$F/a3.py")"
cp "$F/m2.py" "$F/b2.py"; cp "$F/m1e.py" "$F/b1.py"; cp "$F/m3.py" "$F/b3.py"
ok "only the open file rewritten is caught"      0 "$(multi "$F/b1.py" "$F/b2.py" "$F/b3.py")"
cp "$F/m1e.py" "$F/c1.py"; cp "$F/m2e.py" "$F/c2.py"; printf 'e = 5\nf = 6\n' > "$F/c3.py"; printf 'x' >> "$F/c3.py"
ok "a file the search never matched is caught"   0 "$(multi "$F/c1.py" "$F/c2.py" "$F/c3.py")"

# 6. the two sides of the case row must be able to disagree: if one expectation accepted the other's output,
# a build that ignores the toggle would pass both.
printf 'x = ID\ny = ID\nz = ID\n' > "$F/ci.py"; printf 'x = ID\ny = Token\nz = TOKEN\n' > "$F/cs.py"
ok "[aa] output is not accepted by the [Aa] expectation" 0 "$(cmp -s "$F/cs.py" "$F/ci.py" && echo 1 || echo 0)"
ok "[Aa] output is not accepted by the [aa] expectation" 0 "$(cmp -s "$F/ci.py" "$F/cs.py" && echo 1 || echo 0)"

echo "SELFTEST: $P checks, $([ "$BAD" = 0 ] && echo 'every predicate tells the shapes apart' || echo FAIL)"
exit $BAD
