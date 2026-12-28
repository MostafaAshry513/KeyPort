#!/usr/bin/env bash
# snippet_jvm_tests.sh - run the six snippet test files on a bare JVM, with no Android toolchain and no device.
#
# WHY THIS EXISTS. SnippetEngine.kt:931 calls Syntax.scopeFor(), Syntax.kt imports android and the sora/tm4e registries,
# and so the 46 snippet cases could only be run inside the Gradle build. That made the whole snippet family unmeasurable
# from a shell: no mutation could be applied and re-run, and "the tests pass" was a claim about a build rather than an
# observation. jvm/SyntaxStub.kt restores the two lookup tables, and this script runs the family against it.
#
# WHAT IT IS NOT. It is not a device row and it produces no row: it compiles the same test sources the build compiles and
# runs them with JUnit's own runner. A green here is a green on the snippet LOGIC, with the limits the stub's header
# names - in particular snippetsAllowedFor is a copy, so the member-access case cannot fail here.
#
# USAGE
#   KOTLINC=... KOTLIN_STDLIB=... JUNIT_CP=... bash tools/qa/jvm/snippet_jvm_tests.sh
#   every one of the three is required and named in the error when it is missing: a harness that silently skips is a
#   harness that reports a green it never ran.
set -u
cd "$(dirname "$0")/../../.." || exit 2   # the repo root: tools/qa/jvm is three levels down
KOTLINC=${KOTLINC:-}; KOTLIN_STDLIB=${KOTLIN_STDLIB:-}; JUNIT_CP=${JUNIT_CP:-}
missing=""
[ -n "$KOTLINC" ] || missing="$missing KOTLINC"
[ -n "$KOTLIN_STDLIB" ] || missing="$missing KOTLIN_STDLIB"
[ -n "$JUNIT_CP" ] || missing="$missing JUNIT_CP"
if [ -n "$missing" ]; then
  echo "snippet_jvm_tests: not run - missing$missing (this harness compiles the test sources itself, so it needs a kotlinc, its stdlib and a junit+hamcrest classpath; there is no fallback because a skipped compile is a green that never happened)" >&2
  exit 2
fi
OUT=$(mktemp -d) || exit 2
trap 'rm -rf "$OUT"' EXIT
D=app/src/main/kotlin/app/keyport/ide
T=app/src/test/kotlin/app/keyport/ide
CLASSES="app.keyport.ide.SnippetEngineTest app.keyport.ide.SnippetGroovyPhpTest app.keyport.ide.SnippetLanguageTest app.keyport.ide.SnippetPackSelectionTest app.keyport.ide.SnippetPublishTest app.keyport.ide.SnippetStopPlacementTest"
echo "snippet_jvm_tests: compiling $D/SnippetEngine.kt + ConfigNames + DotenvName + tools/qa/jvm/SyntaxStub.kt and the six test files"
# shellcheck disable=SC2086
"$KOTLINC" -cp "$KOTLIN_STDLIB:$JUNIT_CP" \
  "$D/SnippetEngine.kt" "$D/ConfigNames.kt" "$D/DotenvName.kt" tools/qa/jvm/SyntaxStub.kt \
  $(for c in $CLASSES; do echo "$T/$(basename "${c//app.keyport.ide./}").kt"; done) \
  -d "$OUT/cls" 2>&1 | grep -v '^warning:' || true
if [ ! -d "$OUT/cls" ]; then echo "snippet_jvm_tests: the compile produced no classes, so nothing ran" >&2; exit 2; fi
rc=0
for c in $CLASSES; do
  line=$(java -cp "$OUT/cls:$KOTLIN_STDLIB:$JUNIT_CP" org.junit.runner.JUnitCore "$c" 2>&1 | grep -E '^OK \(|^Tests run:' | tail -1)
  printf '  %-42s %s\n' "${c#app.keyport.ide.}" "${line:-no result line - the runner did not report}"
  case "$line" in OK*) ;; *) rc=1 ;; esac
done
echo "snippet_jvm_tests: $([ "$rc" = 0 ] && echo 'every class reported OK' || echo 'at least one class failed or reported nothing')"
exit $rc
