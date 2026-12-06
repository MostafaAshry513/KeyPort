#!/usr/bin/env bash
# KeyPort F13 rows: the grammar for each extra language actually resolves, read from the app's own log.
# Usage: f13_grammar_rows.sh app-debug.apk outdir
#
# F13's acceptance line was "C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile files are coloured
# (visual check per language)", which only a picture can judge. The property asserted here is the resolution
# behind it: opening a file with that extension must make the app resolve the matching TextMate grammar.
#
# The app answers that question itself. Syntax.language() logs "tm: <scope> -> resolved" only after
# TextMateLanguage.create() returned, and that call throws when the scope has no registered grammar, so a
# missing grammar logs "tm: <scope> -> not found" and then fails as it did before. Nothing falls back to plain
# text silently, and the row reads that line from logcat for the file it just opened.
#
# GRAMMAR_OFF=1 runs the same steps against a build with the extra grammars removed from the assets
# (tools/qa/mutations/grammars-off.patch). Every row must FAIL there and F13CTL passes only when all nine do:
# a grammar that quietly fails to load would look exactly like a grammar that works.
#
# GRAMMARS_BROKEN=1 runs against a build whose languages-extra.json is truncated mid-string
# (tools/qa/mutations/grammars-broken.patch). F13BROKEN then requires the app to name that file in logcat, to still
# be running, and to still resolve source.python from languages.json. On an intact build the same row requires the
# absence of that line and the presence of the count the app reports after loading. Before the fix in Syntax.init
# the parse error was swallowed by runCatching, so on the broken build the app lost all nine grammars and said
# nothing at all: the row reads the one line that separates the two behaviours.
APK=$1; OUT=${2:-f13-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v time > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
declare -A K=([o]=43 [enter]=66)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tap_text() { dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
alive() { $ADB shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
ROWN=0; ROWPASS=0
row() { ROWN=$((ROWN+1)); [ "$3" = 1 ] && ROWPASS=$((ROWPASS+1))
  if [ "${GRAMMAR_OFF:-0}" = 1 ]; then
    if [ "$3" = 1 ]; then res "$1-CTRL" "$2 [control build: extra grammars removed]" 0 "$4"; else res "$1-CTRL" "$2 [control build: extra grammars removed]" 1 "$4"; fi
  else res "$1" "$2" "$3" "$4"; fi; }
fresh() { $ADB shell am force-stop $PKG; sleep 1; $ADB shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logtail(){ tail -n +${LOGMARK:-1} "$OUT/logcat-full.txt"; }
catfile() { $ADB exec-out cat "/sdcard/Download/$1" 2>/dev/null; }
# The file is pushed, then opened through the SAF picker (the app has no VIEW intent filter).
openfile() { # name  (fixture already in /tmp/f13in/)
  $ADB push "/tmp/f13in/$1" "/sdcard/Download/$1" >/dev/null
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///sdcard/Download/$1" >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
  local n=0
  while [ $n -lt 5 ]; do tapt "saf_$n" "^$1\$" && { sleep 4; return 0; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Downloads$'
  n=0; while [ $n -lt 5 ]; do tapt "saf_d$n" "^$1\$" && { sleep 4; return 0; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  return 1; }
mkdir -p /tmp/f13in
printf 'package main\n\nfunc main() {\n\tprintln("hi")\n}\n' > /tmp/f13in/f13.go
printf 'const n: number = 1\nfunction add(a: number, b: number) { return a + b }\n' > /tmp/f13in/f13.ts
printf 'name: keyport\nlist:\n  - one\n  - two\n' > /tmp/f13in/f13.yaml
printf '[section]\nname = "keyport"\ncount = 3\n' > /tmp/f13in/f13.toml
printf 'SELECT id, name FROM files WHERE id = 1;\n' > /tmp/f13in/f13.sql
printf '#include <stdio.h>\n\nint main(void) { return 0; }\n' > /tmp/f13in/f13.c
printf '#include <iostream>\n\nint main() { std::cout << 1; return 0; }\n' > /tmp/f13in/f13.cpp
printf 'fn main() {\n    let x: i32 = 1;\n    println!("{}", x);\n}\n' > /tmp/f13in/f13.rs
printf 'FROM alpine:3.19\nRUN apk add --no-cache curl\n' > /tmp/f13in/Dockerfile
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15

# ===== one row per language: the app resolved that scope's grammar for that file =====
grammar_row() { # id  file  scope  label
  markl
  openfile "$2"; local opened=$?
  sleep 2
  # Unpinned on purpose. Pinned on the expected scope, a build that resolves the WRONG grammar prints nothing this
  # grep can see, and "no line" is also what a crash before the first log looks like - the one failure this row
  # exists to catch would be reported as a different one. Take the last resolution line of any scope instead, then
  # compare the scope it names against the expected one, and put that scope in the evidence column.
  local tl; tl=$(logtail | grep -E 'tm: [^ ]+ -> (resolved|not found)' | tail -1)
  local sc; sc=$(printf '%s' "$tl" | sed -nE 's/.*tm: ([^ ]+) -> .*/\1/p')
  local st; st=$(printf '%s' "$tl" | sed -nE 's/.* -> (resolved|not found).*/\1/p')
  # The resolved grammar's own id, from the same line: "tm: <scope> -> resolved (<id>)". Asserting only "resolved"
  # would pass on an extension mapped to a different grammar that exists, which is the bug this row is for.
  local gid; gid=$(printf '%s' "$tl" | sed -nE 's/.*-> resolved \(([^)]*)\).*/\1/p')
  local tab; tab=$(texts "$1" >/dev/null; grep -oE "text=\"(● )?$2\"" "$OUT/$1.xml" | head -1 | sed 's/text="//;s/"$//;s/^● //')
  row "$1" "$4: a $2 file opens and the app resolves $3 as the grammar for it (tab '${tab:-none}', scope in the log '${sc:-none}' expect '$3', state '${st:-none}' expect resolved, resolved id '${gid:-none}')" \
    $([ "$opened" = 0 ] && [ -n "$tab" ] && [ "$sc" = "$3" ] && [ "$st" = resolved ] && [ "$gid" = "$3" ] && echo 1 || echo 0) "$1.xml; logcat '$PKG': scope '${sc:-none}' expect '$3', state '${st:-none}', resolved id '${gid:-none}'"
}
grammar_row F13-GO    f13.go     source.go         "Go grammar"
grammar_row F13-TS    f13.ts     source.ts         "TypeScript grammar"
grammar_row F13-YAML  f13.yaml   source.yaml       "YAML grammar"
grammar_row F13-TOML  f13.toml   source.toml       "TOML grammar"
grammar_row F13-SQL   f13.sql    source.sql        "SQL grammar"
grammar_row F13-C     f13.c      source.c          "C grammar"
grammar_row F13-CPP   f13.cpp    source.cpp        "C++ grammar"
grammar_row F13-RS    f13.rs     source.rust       "Rust grammar"
grammar_row F13-DOCKER Dockerfile source.dockerfile "Dockerfile grammar"

# ===== the definition file itself: a broken one must be reported, not swallowed =====
printf 'def main():\n    print("hi")\n' > /tmp/f13in/f13.py
markl
UNREAD=$(grep -c 'languages-extra\.json -> unreadable' "$OUT/logcat-full.txt")
COUNT=$(grep -o 'languages-extra\.json -> [0-9]* grammars' "$OUT/logcat-full.txt" | tail -1)
if [ "${GRAMMARS_BROKEN:-0}" = 1 ]; then
  # the app came up with a file it could not parse: it must say which file, and must still work otherwise
  ALIVE=0; alive && ALIVE=1
  markl; openfile f13.py; sleep 2
  PYRES=$(logtail | grep -c 'tm: source.python -> resolved')
  B_OK=$([ "$UNREAD" -ge 1 ] && [ "$ALIVE" = 1 ] && [ "$PYRES" -ge 1 ] && echo 1 || echo 0)
  res F13BROKEN "broken languages-extra.json: the app names the file it could not parse instead of losing nine grammars quietly (unreadable lines: $UNREAD, app running: $ALIVE, python still resolved: $PYRES)" \
    $B_OK "logcat-full.txt; count line: '${COUNT:-none}'"
else
  B_OK=$([ "$UNREAD" = 0 ] && [ -n "$COUNT" ] && echo 1 || echo 0)
  res F13BROKEN "intact languages-extra.json: no 'unreadable' line, and the app reports the grammars it loaded" \
    $B_OK "logcat-full.txt; count line: '${COUNT:-none}', unreadable lines: $UNREAD"
fi

if [ "${GRAMMAR_OFF:-0}" = 1 ]; then
  CTRL_OK=1; [ "$ROWPASS" = 0 ] || CTRL_OK=0
  res F13CTL "control build (extra grammars removed): all $ROWN F13 rows must go red (they passed: $ROWPASS)" $CTRL_OK \
    "each row above is inverted; a grammar that silently falls back to plain text would pass and fail this control"
fi
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"
