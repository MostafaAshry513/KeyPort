#!/usr/bin/env bash
# Grammar load probe: runs the real tm4e/sora-editor grammar loader against a textmate assets tree.
#
#   ./run.sh <repo-root>
#
# Needs: bash, curl, unzip, zip-free python3, a JDK 17+ (the language-textmate classes are Java 17 bytecode,
# JDK 11 fails with "class file major version 61"), and kotlinc 1.9+ (KOTLINC or on PATH).
# Everything else (language-textmate, gson, joni, jcodings) is downloaded from Maven Central into ./work.
set -euo pipefail
REPO=${1:?usage: ./run.sh <repo-root>}
HERE=$(cd "$(dirname "$0")" && pwd)
WORK="$HERE/work"
KOTLINC=${KOTLINC:-kotlinc}
JAVA=${JAVA:-java}
# the runtime classpath needs kotlin-stdlib; take it from the same SDK as kotlinc unless given
if [ -z "${KOTLIN_STDLIB:-}" ]; then
  KC=$(command -v "$KOTLINC" || true)
  [ -n "$KC" ] || { echo "kotlinc not found; set KOTLINC=/path/to/kotlinc" >&2; exit 1; }
  KOTLIN_STDLIB=$(cd "$(dirname "$KC")/../lib" && pwd)/kotlin-stdlib.jar
fi
[ -f "$KOTLIN_STDLIB" ] || { echo "kotlin-stdlib.jar not found at $KOTLIN_STDLIB; set KOTLIN_STDLIB" >&2; exit 1; }
M=https://repo1.maven.org/maven2

mkdir -p "$WORK"
fetch() { [ -f "$WORK/$(basename "$1")" ] || curl -sSL --max-time 120 "$1" -o "$WORK/$(basename "$1")"; }
fetch $M/io/github/rosemoe/language-textmate/0.24.4/language-textmate-0.24.4.aar
fetch $M/com/google/code/gson/gson/2.11.0/gson-2.11.0.jar
fetch $M/org/jruby/joni/joni/2.2.6/joni-2.2.6.jar
fetch $M/org/jruby/jcodings/jcodings/1.0.58/jcodings-1.0.58.jar

# the AAR ships classes.jar; kotlinc 1.9 rejects the .kotlin_module entries, so strip META-INF
rm -rf "$WORK/aar" && mkdir -p "$WORK/aar"
unzip -q -o "$WORK/language-textmate-0.24.4.aar" classes.jar -d "$WORK/aar"
unzip -q -o "$WORK/aar/classes.jar" -d "$WORK/aar/classes"
rm -rf "$WORK/aar/classes/META-INF"
python3 - "$WORK/aar/classes" "$WORK/aar/classes-clean.jar" <<'PYJAR'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(src):
        for f in files:
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, src))
PYJAR

CP="$WORK/cls:$WORK/aar/classes-clean.jar:$KOTLIN_STDLIB:$WORK/gson-2.11.0.jar:$WORK/joni-2.2.6.jar:$WORK/jcodings-1.0.58.jar"
"$KOTLINC" -nowarn -cp "$WORK/aar/classes-clean.jar:$KOTLIN_STDLIB" \
  "$HERE/GrammarLoadProbe.kt" "$HERE/LoggerStub.kt" "$HERE/AndroidStub.kt" -d "$WORK/cls" 2>&1 | grep -v '^warning:' || true
RUNCP="$CP"

echo "### 1. shipped tree, main index (markdown + builtins)"
"$JAVA" -cp "$RUNCP" GrammarLoadProbeKt "$REPO/app/src/main/assets" textmate/languages.json \
  text.html.markdown source.kotlin source.java source.python source.json source.js source.css text.html.basic text.xml source.shell

echo
echo "### 2. shipped tree, extra index (the 14 extra grammars)"
"$JAVA" -cp "$RUNCP" GrammarLoadProbeKt "$REPO/app/src/main/assets" textmate/languages-extra.json \
  source.c source.cpp source.go source.rust source.ts source.yaml source.toml source.sql source.dockerfile

echo
"$HERE/make-broken-trees.sh" "$REPO" "$WORK/trees"

echo "### 3. broken tree A: index lists a grammar whose file does not exist"
"$JAVA" -cp "$RUNCP" GrammarLoadProbeKt "$WORK/trees/stale-entry" textmate/languages-extra.json \
  source.c source.cpp source.go source.rust source.ts source.yaml source.toml source.sql source.dockerfile || true

echo
echo "### 4. broken tree B: grammar file declares a different scopeName than the index"
"$JAVA" -cp "$RUNCP" GrammarLoadProbeKt "$WORK/trees/scope-mismatch" textmate/languages-extra.json \
  source.c source.cpp source.go source.rust source.ts source.yaml source.toml source.sql source.dockerfile || true

echo
echo "Read the 'scopes lost' line: on the shipped tree it must be 0 of 9 and 0 of 10."
echo "On tree A the loader loses all nine: loadGrammars reads the index as one stream and the missing file"
echo "throws while the index is being prepared, so nothing is registered at all."
echo "On tree B it loses three (toml, sql, dockerfile): the scope-name check throws at the yaml entry and the"
echo "stream ends there, so yaml loads and the three entries after it never do."
echo "The 'loaded:' line is the size of the list loadGrammars returned - the number Syntax logs as"
echo "'N grammars': 10 for the main index, 14 for the extra one, -1 when the call threw."
