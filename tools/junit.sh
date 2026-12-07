#!/usr/bin/env bash
# Local JVM unit-test run: compile exactly the files you name, then run every *Test class among them.
#
# WHAT A GREEN HERE PROVES, AND WHAT IT DOES NOT
#   It proves that the files you passed compile together against real JUnit, and that their test methods pass.
#   It proves NOTHING about any file you did not pass. This is not a nitpick - it is how a branch that has never
#   built was reported green twice on 2026-12-07: the harness was handed the Git* sources and the two test files,
#   so it compiled those, ran 28 tests, and reported 28 green. MainActivity.kt was not among them and could not
#   be: it needs the Android SDK, androidx and the sora fork. That tree carried MainActivity.kt's git-panel label
#   line twice - a call that takes the next call's Unit as its String argument and never closes - so the debug
#   build failed in 54 seconds on every branch cut from it, while every local report about those branches said
#   "green". Nobody lied; the harness was answering a narrower question than the one being asked.
#
#   So: a green here is never "the branch builds". The build is proved by
#       gradle :app:compileDebugUnitTestKotlin     (Compile check, about a minute, no emulator)
#   or by an assembleDebug that produced an APK. Quote a run of this script with the file list it compiled, never
#   as a bare "tests green", and never as evidence that a feature works on a device - for that, rows on a build.
#
#   Same trap, one level down: `kotlinc SomeFile.kt` with no Android classpath reports unresolved references and
#   stops there. That is a PARSE check. It cannot tell you the file type-checks, and an unresolved-reference
#   error can hide the real one behind it. Do not read "it parses" as "it compiles".
#
# USAGE
#   tools/junit.sh FILE.kt [FILE.kt ...]
#
#   tools/junit.sh app/src/main/kotlin/app/keyport/ide/GitParse.kt \
#                  app/src/main/kotlin/app/keyport/ide/GitPatch.kt \
#                  app/src/test/kotlin/app/keyport/ide/HunkMappingTest.kt
#
# ENVIRONMENT
#   KOTLINC       kotlinc binary        (default: kotlinc on PATH)
#   JUNIT_JAR     junit-4.x jar         (default: /tmp/junit-4.13.2.jar)
#   HAMCREST_JAR  hamcrest-core jar     (default: /tmp/hamcrest-core-1.3.jar)
#   OUT           work directory        (default: /tmp/junit-out, wiped each run)
#
# Exit 0 when every test class passed, 1 when a test failed, 2 when the run could not start (a missing jar, no
# kotlinc, or a file that does not exist) - a harness that cannot run must never look like a harness that passed.
set -u
[ $# -gt 0 ] || { echo "usage: tools/junit.sh FILE.kt [FILE.kt ...]" >&2; exit 2; }
KOTLINC=${KOTLINC:-$(command -v kotlinc || true)}
JUNIT_JAR=${JUNIT_JAR:-/tmp/junit-4.13.2.jar}
HAMCREST_JAR=${HAMCREST_JAR:-/tmp/hamcrest-core-1.3.jar}
OUT=${OUT:-/tmp/junit-out}
for f in "$@"; do [ -f "$f" ] || { echo "no such file: $f" >&2; exit 2; }; done
[ -n "$KOTLINC" ] && [ -x "$KOTLINC" ] || { echo "no kotlinc: set KOTLINC=/path/to/kotlinc" >&2; exit 2; }
for j in "$JUNIT_JAR" "$HAMCREST_JAR"; do [ -f "$j" ] || { echo "missing jar: $j (set JUNIT_JAR/HAMCREST_JAR)" >&2; exit 2; }; done

# The classes to run are the files named *Test.kt; a helper file (a fake, a fixture) is compiled but not run.
classes=()
for f in "$@"; do
  base=$(basename "$f" .kt)
  case "$base" in *Test) classes+=("$(sed -n 's/^package \([A-Za-z0-9_.]*\).*/\1/p' "$f" | head -1).$base");; esac
done
[ ${#classes[@]} -gt 0 ] || { echo "no *Test.kt among the files given - nothing to run (compiling only would hide that)" >&2; exit 2; }

rm -rf "$OUT" && mkdir -p "$OUT"
echo "== compiling ${#classes[@]} test class(es) from $# file(s):"
printf '   %s\n' "$@"
"$KOTLINC" -nowarn -cp "$JUNIT_JAR:$HAMCREST_JAR" -d "$OUT/run.jar" "$@" || {
  echo "== COMPILE FAILED: this is a real failure in the files above, and it is the only thing this run proves" >&2
  exit 1; }
STDLIB=$(cd "$(dirname "$KOTLINC")/../lib" && pwd)/kotlin-stdlib.jar
[ -f "$STDLIB" ] || { echo "missing $STDLIB - point KOTLINC at a full kotlinc distribution" >&2; exit 2; }
echo "== compiled. A green below covers these files and no others - it is not a build."
java -cp "$OUT/run.jar:$JUNIT_JAR:$HAMCREST_JAR:$STDLIB" org.junit.runner.JUnitCore "${classes[@]}"
