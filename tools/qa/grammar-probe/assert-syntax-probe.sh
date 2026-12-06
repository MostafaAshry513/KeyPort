#!/usr/bin/env bash
# Assertions on top of run-syntax-probe.sh (run that first, it builds ./work). Usage: ./assert-syntax-probe.sh <repo-root>
# Each line prints PASS or FAIL. KR=1 turns the three index/languageConfiguration rows back into KNOWN-RED (for a pre-patch-9 tree).
set -uo pipefail
REPO=${1:?usage: ./assert-syntax-probe.sh <repo-root>}
HERE=$(cd "$(dirname "$0")" && pwd); WORK="$HERE/work"; JAVA=${JAVA:-java}
KR=${KR:-0}
RUNCP="$WORK/cls:$WORK/aar/classes-clean.jar:$(ls "$WORK"/gson-*.jar):$(ls "$WORK"/joni-*.jar):$(ls "$WORK"/jcodings-*.jar):${KOTLIN_STDLIB:-$(cd "$(dirname "$(command -v ${KOTLINC:-kotlinc})")/../lib" && pwd)/kotlin-stdlib.jar}"
ASSETS="$REPO/app/src/main/assets"; T="$WORK/trees2"; rm -rf "$T"; mkdir -p "$T"
FAILS=0
N=$(python3 -c "import json,sys;print(len(json.load(open(sys.argv[1]))['languages']))" "$ASSETS/textmate/languages-extra.json"); M=$((N-1))
say() { echo "$1 | $2 | $3"; if [ "$1" = FAIL ]; then FAILS=$((FAILS+1)); fi; return 0; }
probe() { "$JAVA" -cp "$RUNCP" SyntaxProbeKt "$@" 2>&1; }
field() { echo "$1" | sed -n "s/^$2: *\([0-9]*\).*/\1/p" | head -1; }
# a rule that must hold now
must() { # name, ok(0/1), detail
  if [ "$2" = 1 ]; then say PASS "$1" "$3"; else say FAIL "$1" "$3"; fi; }
# patch 9 made these green on the nine-patch tree (measured, see README); a red row is now a FAIL
kr() { if [ "$2" = 1 ]; then say PASS "$1" "$3 (green: flip KR=0)"; elif [ "$KR" = 1 ]; then say KNOWN-RED "$1" "$3"; else say FAIL "$1" "$3"; fi; }

OUT=$(probe "$ASSETS" textmate/languages-extra.json)
must CLEAN-LOADS-ALL "$([ "$(field "$OUT" loaded)" = "$N" ] && [ "$(field "$OUT" failed)" = 0 ] && ! echo "$OUT" | grep -q 'THREW\|NOT REGISTERED' && echo 1 || echo 0)" "loaded $(field "$OUT" loaded), failed $(field "$OUT" failed)"

# per-entry failures: lose exactly one, log exactly one
cp -r "$ASSETS" "$T/missing"; python3 - "$T/missing" <<'P'
import json,os,sys
r=sys.argv[1]; p=r+"/textmate/languages-extra.json"; d=json.load(open(p))
for e in d["languages"]:
    if e["scopeName"]=="source.yaml": os.remove(os.path.join(r,e["grammar"]))
P
OUT=$(probe "$T/missing" textmate/languages-extra.json)
must DROP-FILE-ONE-LOST "$([ "$(field "$OUT" loaded)" = "$M" ] && [ "$(field "$OUT" failed)" = 1 ] && echo 1 || echo 0)" "loaded $(field "$OUT" loaded), failed $(field "$OUT" failed)"
must DROP-FILE-LOGGED "$([ "$(field "$OUT" logged)" -ge 1 ] 2>/dev/null && echo 1 || echo 0)" "logged $(field "$OUT" logged)"
cp -r "$ASSETS" "$T/scope"; python3 - "$T/scope/textmate/languages-extra.json" <<'P'
import json,sys
p=sys.argv[1]; d=json.load(open(p))
for e in d["languages"]:
    if e["scopeName"]=="source.yaml": e["scopeName"]="source.yaml.wrong"
json.dump(d,open(p,"w"))
P
OUT=$(probe "$T/scope" textmate/languages-extra.json)
must DROP-SCOPE-ONE-LOST "$([ "$(field "$OUT" loaded)" = "$M" ] && [ "$(field "$OUT" failed)" = 1 ] && echo 1 || echo 0)" "loaded $(field "$OUT" loaded), failed $(field "$OUT" failed)"
must DROP-SCOPE-LOGGED "$([ "$(field "$OUT" logged)" -ge 1 ] 2>/dev/null && echo 1 || echo 0)" "logged $(field "$OUT" logged)"

# index-level: a missing and a corrupt index must each leave a log line (the loader result is thrown away by init)
cp -r "$ASSETS" "$T/noindex"; rm -f "$T/noindex/textmate/languages-extra.json"
OUT=$(probe "$T/noindex" textmate/languages-extra.json)
kr INDEX-MISSING-LOGGED "$([ "$(field "$OUT" logged)" -ge 1 ] 2>/dev/null && echo 1 || echo 0)" "logged $(field "$OUT" logged)"
cp -r "$ASSETS" "$T/badindex"; echo '{}' > "$T/badindex/textmate/languages-extra.json"
OUT=$(probe "$T/badindex" textmate/languages-extra.json)
kr INDEX-CORRUPT-LOGGED "$([ "$(field "$OUT" logged)" -ge 1 ] 2>/dev/null && echo 1 || echo 0)" "logged $(field "$OUT" logged)"

# languageConfiguration gone: the language loads and tokenizes but loses folding, so the loader has to say so
cp -r "$ASSETS" "$T/noconf"; rm -f "$T/noconf/textmate/css/language-configuration.json"
OUT=$(probe "$T/noconf" textmate/languages.json)
kr LANGCONF-MISSING-LOGGED "$([ "$(field "$OUT" logged)" -ge 1 ] 2>/dev/null && echo 1 || echo 0)" "logged $(field "$OUT" logged); css still loaded: $(echo "$OUT" | grep -c source.css)"
# the log texts, pinned: a line count alone would pass on an unrelated log line
pin() { # name, probe output, literal: decided by one if, never by the return code of say
  if echo "$2" | grep -qF "$3"; then say PASS "$1" "log has: $3"
  elif [ "$KR" = 1 ]; then say KNOWN-RED "$1" "missing: $3"
  else say FAIL "$1" "missing: $3"; fi
}
pin INDEX-MISSING-TEXT "$(probe "$T/noindex" textmate/languages-extra.json)" "did not load: index file not found"
printf '{"languages": [' > "$T/badindex/textmate/languages-extra.json"
pin INDEX-MALFORMED-TEXT "$(probe "$T/badindex" textmate/languages-extra.json)" "index is not valid JSON"
echo '{}' > "$T/badindex/textmate/languages-extra.json"
pin INDEX-NOLANGS-TEXT "$(probe "$T/badindex" textmate/languages-extra.json)" "index has no languages list"
pin LANGCONF-TEXT "$OUT" "is missing, so it highlights but does not fold"
echo "FAIL count: $FAILS (KNOWN-RED rows are not PASS)"; [ "$FAILS" = 0 ]
