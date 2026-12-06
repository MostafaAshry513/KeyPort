#!/usr/bin/env bash
# Drives the app's own grammar loader (Syntax.loadGrammarIndex) against a broken textmate tree.
#   ./run-syntax-probe.sh <repo-root>
# Needs JDK 17+, kotlinc 1.9+, curl, unzip, python3. Fetches language-textmate 0.24.4 + gson + joni + jcodings.
set -euo pipefail
REPO=${1:?usage: ./run-syntax-probe.sh <repo-root>}
HERE=$(cd "$(dirname "$0")" && pwd)
WORK="$HERE/work"; SRC="$HERE/gen"
KOTLINC=${KOTLINC:-kotlinc}; JAVA=${JAVA:-java}
if [ -z "${KOTLIN_STDLIB:-}" ]; then
  KC=$(command -v "$KOTLINC" || true); [ -n "$KC" ] || { echo "kotlinc not found; set KOTLINC" >&2; exit 1; }
  KOTLIN_STDLIB=$(cd "$(dirname "$KC")/../lib" && pwd)/kotlin-stdlib.jar
fi
M=https://repo1.maven.org/maven2
mkdir -p "$WORK" "$SRC"
fetch() { [ -f "$WORK/$(basename "$1")" ] || curl -sSL --max-time 120 "$1" -o "$WORK/$(basename "$1")"; }
fetch $M/io/github/rosemoe/language-textmate/0.24.4/language-textmate-0.24.4.aar
fetch $M/com/google/code/gson/gson/2.11.0/gson-2.11.0.jar
fetch $M/org/jruby/joni/joni/2.2.6/joni-2.2.6.jar
fetch $M/org/jruby/jcodings/jcodings/1.0.58/jcodings-1.0.58.jar
rm -rf "$WORK/aar"; mkdir -p "$WORK/aar"
unzip -q -o "$WORK/language-textmate-0.24.4.aar" classes.jar -d "$WORK/aar"
unzip -q -o "$WORK/aar/classes.jar" -d "$WORK/aar/classes"
rm -rf "$WORK/aar/classes/META-INF"   # kotlinc 1.9 rejects the .kotlin_module entries
python3 - "$WORK/aar/classes" "$WORK/aar/classes-clean.jar" <<'PYJAR'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(src):
        for f in files:
            p = os.path.join(root, f); z.write(p, os.path.relpath(p, src))
PYJAR

python3 "$HERE/extract_loader.py" "$REPO" "$SRC"
CP="$WORK/aar/classes-clean.jar:$KOTLIN_STDLIB:$WORK/gson-2.11.0.jar:$WORK/joni-2.2.6.jar:$WORK/jcodings-1.0.58.jar"
# a compile error has to stop the run here, not surface later as a missing main class
rm -rf "$WORK/cls"
if ! "$KOTLINC" -nowarn -cp "$CP" "$SRC/SyntaxLoaderExtract.kt" "$SRC/MiniJsonExtract.kt" \
  "$HERE/LogStub.kt" "$HERE/LoggerStub.kt" "$HERE/AndroidStub.kt" "$HERE/SyntaxProbe.kt" -d "$WORK/cls" > "$WORK/kotlinc.log" 2>&1; then
  grep -v '^warning:' "$WORK/kotlinc.log" >&2; echo "kotlinc failed: the probe did not compile" >&2; exit 1
fi
[ -f "$WORK/cls/SyntaxProbeKt.class" ] || { echo "kotlinc produced no SyntaxProbeKt.class" >&2; exit 1; }
RUNCP="$WORK/cls:$CP"

ASSETS="$REPO/app/src/main/assets"
T="$WORK/trees"; rm -rf "$T"; mkdir -p "$T"
cp -r "$ASSETS" "$T/missing-file"
python3 - "$T/missing-file/textmate/languages-extra.json" "$T/missing-file" <<'PYB'
import json, os, sys
p, root = sys.argv[1], sys.argv[2]
d = json.load(open(p))
for e in d["languages"]:
    if e["scopeName"] == "source.yaml":
        os.remove(os.path.join(root, e["grammar"]))
        print("deleted", e["grammar"])
PYB
cp -r "$ASSETS" "$T/scope-mismatch"
python3 - "$T/scope-mismatch/textmate/languages-extra.json" <<'PYC'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for e in d["languages"]:
    if e["scopeName"] == "source.yaml":
        e["scopeName"] = "source.yaml.wrong"
json.dump(d, open(p, "w"), indent=2)
print("broke the yaml scopeName")
PYC

echo "### clean tree, extra index"
"$JAVA" -cp "$RUNCP" SyntaxProbeKt "$ASSETS" textmate/languages-extra.json
echo
echo "### drop 1: an indexed grammar file is gone"
"$JAVA" -cp "$RUNCP" SyntaxProbeKt "$T/missing-file" textmate/languages-extra.json
echo
echo "### drop 2: an index entry declares the wrong scopeName"
"$JAVA" -cp "$RUNCP" SyntaxProbeKt "$T/scope-mismatch" textmate/languages-extra.json
