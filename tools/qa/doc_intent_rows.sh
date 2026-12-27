#!/usr/bin/env bash
# KeyPort handed-document row: what does the app do with a document another app hands it?
# Usage: doc_intent_rows.sh app-debug.apk outdir
#
# WHY THIS ROW EXISTS. On 2026-12-21 the term_run_local lane opened its fixture with a VIEW intent carrying a content://
# URI from adb shell, and the document never appeared. Two mechanisms produce that and a dump cannot tell them apart: the
# shell cannot delegate a URI grant it does not itself hold, or the app does not open a document handed to it. That lane
# moved to the picker, which is the route a user takes, and this question stayed open.
#
# WHAT THIS ROW IS NOT. It is not an assertion that the app should open a handed document. Nobody has decided that yet,
# and a row that reded on it would be asserting a product decision nobody made. So it MEASURES: it fires the intent,
# watches for the document, and reports which happened.
#   PASS   the document opened - the app accepts a document another app hands it.
#   MANUAL the document did not open. The cell carries the exception from the app's own log when one is there (a
#          SecurityException or a Permission Denial is the app being refused the read grant), and says plainly when the
#          log carries none. A human decides what that means; the row does not.
#
# THE GRANT IS THE POINT OF THE CONTENT URI. --grant-read-uri-permission is what the shell passes to ActivityManager; the
# exception in the log is the only place the answer to "did the grant arrive" is written down, which is why the cell
# quotes it rather than paraphrasing.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
APK=$(apk_arg "$@") || exit 2; OUT=${2:-di-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
alive() { adb shell pidof $PKG >/dev/null; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0); }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
DUMP_SOURCE=file   # the file, not the stream: the lib's dump() reads dump_to when this is set
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
anr_suppress "$OUT" setup || true
adb install -r -t "$APK" >/dev/null || { echo '| DOC-INTENT | a handed document is opened, or the refusal is named | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 10

# THE FIXTURE, READ BACK OFF THE DEVICE BEFORE ANYTHING IS FIRED. A push that reports success and a file that exists are
# two facts, and the first one alone has already hidden a failure in this tree.
printf 'echo DOC-INTENT\n' > "$OUT/handed.sh"
if ! { ${ADB:-adb} push "$OUT/handed.sh" /sdcard/Download/handed.sh > "$OUT/di-push.txt" 2>&1 && printf '%s\n' /sdcard/Download/handed.sh >> "$DF_LIST" && fixture_install_cleanup; }; then
  echo '| DOC-INTENT | a handed document is opened, or the refusal is named | NO-SIGNAL: the fixture could not be pushed to the device (di-push.txt) | di-push.txt |' >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi
PRESENT=$(adb shell "test -f /sdcard/Download/handed.sh && echo 1 || echo 0" | tr -d '\r')
[ "$PRESENT" = 1 ] || {
  echo '| DOC-INTENT | a handed document is opened, or the refusal is named | NO-SIGNAL: the fixture is not on the device after a push that reported success, so no intent could have opened it | di-push.txt' >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2; }

URI='content://com.android.externalstorage.documents/document/primary%3ADownload%2Fhanded.sh'
markl
adb shell am start -a android.intent.action.VIEW -d "'$URI'" -t text/x-sh \
  --grant-read-uri-permission --grant-write-uri-permission -n $PKG/.MainActivity > "$OUT/di-intent.txt" 2>&1
OPENED=0
for i in $(seq 1 12); do
  sleep 2; dump di-open
  grep -q 'handed\.sh' "$OUT/di-open.xml" 2>/dev/null && { OPENED=1; break; }
done
if [ "$OPENED" = 1 ]; then
  res DOC-INTENT "a document handed to the app by another app's VIEW intent is opened in the editor" 1 \
    "the document appeared in the editor after $((i * 2))s (di-open.xml); the intent was a VIEW of $URI with the read grant flag, started from adb shell (di-intent.txt)"
else
  EXC=$(tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -iE 'SecurityException|Permission Denial|FileNotFoundException|ActivityNotFoundException|android.os.*Exception' | head -3 | tr '\n' ' ')
  if [ -n "$EXC" ]; then
    resm DOC-INTENT "a document handed to the app by another app's VIEW intent is opened in the editor" 0 \
      "the document did not open in 24s, and the app's log carries the refusal: $EXC (di-open.xml is the last screen, di-intent.txt the intent). A human decides what that means - no row here asserts the app should open a handed document"
  else
    resm DOC-INTENT "a document handed to the app by another app's VIEW intent is opened in the editor" 0 \
      "the document did not open in 24s and the app's log carries no exception at all, so this row cannot say whether the grant failed, the app ignored the intent, or the file never reached it (di-open.xml, di-intent.txt, logcat-full.txt). A human decides what that means"
  fi
fi
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
grep -q '| FAIL |' "$OUT/results.md" && exit 1
grep -q 'NO-SIGNAL:' "$OUT/results.md" && exit 2
exit 0
