#!/usr/bin/env bash
# No device needed. Checks the two R09 predicates in replace_bytes_rows.sh against the file shapes they must tell
# apart: the correct transform, a transform that rewrites line endings on its way through, and a write that changes
# nothing but touches the file anyway. Usage: replace_bytes_selftest.sh
set -u
F=${1:-/tmp/r09-self}; rm -rf "$F"; mkdir -p "$F"
P=0; BAD=0
ok() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else BAD=1; echo "FAIL $1: want <$2> got <$3>"; fi; }
printf 'alpha = 1\r\nbeta = hello 2\r\ngamma = 3\r\n' > "$F/orig.py"
sed 's/hello/HOLA/' "$F/orig.py" > "$F/expect.py"
# bytesMatch: the predicate the row uses - the pulled file must equal the expected transform exactly.
bytesMatch() { cmp -s "$F/expect.py" "$1" && echo 1 || echo 0; }
crlfIntact() { local n c; n=$(wc -l < "$1" | tr -d ' '); c=$(grep -c $'\r$' "$1" 2>/dev/null || echo 0); [ "$n" = "$c" ] && echo 1 || echo 0; }

# 1. the right outcome
cp "$F/expect.py" "$F/good.py"
ok "correct transform matches"      1 "$(bytesMatch "$F/good.py")"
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
echo "SELFTEST: $P checks, $([ "$BAD" = 0 ] && echo 'both predicates tell the shapes apart' || echo FAIL)"
exit $BAD
