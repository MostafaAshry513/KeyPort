#!/usr/bin/env bash
# openfile_restricted_selftest.sh - a picker stuck where it cannot grant says so, instead of blaming a missing row.
#
# WHY THIS EXISTS
#   The device box's run showed DocumentsUI's restriction dialog ("Can't use this folder", CREATE NEW FOLDER where USE THIS
#   FOLDER belongs) and no kpproj row. openfile() had no branch for that screen, so it walked to its folder-row check and
#   reported "carries no 'kpproj' row" - a named cause, and the wrong one, for nine rows. The branch reads the dialog before
#   any tap. The SABOTAGE arm turns it off and must fall through to the old sentence, which is the red that proves this
#   test can see the branch not firing.
# Run: bash tools/qa/lib/openfile_restricted_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
LIB=$PWD
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

# THE STUBS ARE DEFINED AFTER THE SOURCE, AND THAT IS THE WHOLE TRICK. openfile.inc.sh sources dump.inc.sh and
# text_attrs.inc.sh, so a stub written before it is replaced by the real reader and the function then runs against a device
# that is not there - it returns through a path with no sentence at all, and the test reads an empty WHY as "the branch did
# not fire". Placed after, they are the last word, which is what a fixture needs.
cat > "$OUT/harness.sh" <<'EOS2'
#!/usr/bin/env bash
set -u
LIB=$1; screen=$2
cd "$LIB"
. ./openfile.inc.sh
adb() { case "$*" in *pidof*) echo 4242 ;; *exec-out*) cat "$FIXTURE/$screen" ;; *) return 0 ;; esac; }
dump_to() { cp "$FIXTURE/$screen" "$OUT/$1.xml"; }
text_attrs_center() { return 1; }   # nothing matches, so the flow reaches the check under test
OPENFILE_WHY=""
openfile probe.txt kpproj >/dev/null 2>&1; rc=$?
printf 'rc=%s why=%s\n' "$rc" "$OPENFILE_WHY"
EOS2

mkdir -p "$OUT/fix"
cat > "$OUT/fix/restricted.xml" <<'XML'
<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0"><node index="0" text="" package="com.google.android.documentsui"><node index="1" text="Can't use this folder" package="com.google.android.documentsui" /><node index="2" text="CREATE NEW FOLDER" package="com.google.android.documentsui" /></node></hierarchy>
XML
cat > "$OUT/fix/plain.xml" <<'XML'
<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0"><node index="0" text="" package="com.google.android.documentsui"><node index="1" text="Documents" package="com.google.android.documentsui" /></node></hierarchy>
XML

FIXTURE="$OUT/fix" bash "$OUT/harness.sh" "$LIB" restricted.xml > "$OUT/out1" 2>&1
ok 'the restriction dialog is named instead of a missing folder row' \
   "$(grep -c "opened on a location it cannot grant" "$OUT/out1")" '1'
ok 'the function refuses, and says the app refused nothing' \
   "$(grep -c 'rc=1 why=.*the app refused nothing' "$OUT/out1")" '1'

FIXTURE="$OUT/fix" bash "$OUT/harness.sh" "$LIB" plain.xml > "$OUT/out2" 2>&1
ok 'a plain picker screen does not take the new branch' \
   "$(grep -c 'opened on a location it cannot grant' "$OUT/out2")" '0'

FIXTURE="$OUT/fix" SABOTAGE_OPENFILE_RESTRICTED=1 bash "$OUT/harness.sh" "$LIB" restricted.xml > "$OUT/out3" 2>&1
ok 'SABOTAGE: with the branch off the same screen falls through to the old sentence (this is the red)' \
   "$(grep -c 'opened on a location it cannot grant' "$OUT/out3")" '0'
ok 'and the SABOTAGE arm still refuses for a reason of its own, so it is not silence' \
   "$(grep -c 'rc=1 why=.\+' "$OUT/out3")" '1'

# THE DEPENDENCY THIS FILE USES AND DID NOT SOURCE. openfile()'s DOPEN branch calls row_window_close(), and three of its
# callers never source row_window.inc.sh - so on those the branch calls a function that is not there, in the one path that
# writes a row instead of abstaining. The check is that a bare shell which sources openfile.inc.sh and nothing else has the
# function: that is the whole contract a library owes its caller, and it is the same contract the header states for the
# reader ("THE READER THIS FILE NEEDS IS HERE, NOT IN THE CALLER").
cat > "$OUT/dep.sh" <<'EOS3'
set -u
cd "$1"
. ./openfile.inc.sh
declare -F row_window_close >/dev/null && echo present || echo missing
EOS3
ok 'openfile.inc.sh sources the row window it calls, so a caller that does not source it still works' \
   "$(bash "$OUT/dep.sh" "$LIB")" 'present'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
