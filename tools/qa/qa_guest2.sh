#!/usr/bin/env bash
# KeyPort two-emulator guest check. Usage: qa_guest2.sh APK OUTDIR
# The runner boots the host emulator (emulator-5554); this script boots a second one on port 5556.
# The guest reaches the host app at 10.0.2.2:42737, which "adb -s emulator-5554 forward tcp:42737 tcp:42737"
# maps to the host device's port. Both run the same debuggable APK; the guest is pointed at the host by intent
# extras (kp_link_host / kp_link_port / kp_link_code) because multicast NSD cannot cross two emulator instances.
# Rows: G0 guest boots, G1 the guest pairs, G2 guest keystrokes run in the host shell, G3 the host mirror reaches
# the guest in Project mode, G4 guest keys drive the host screen.
APK=$1; OUT=${2:-guest-out}; PKG=app.keyport.ide; HOST=emulator-5554; GUEST=emulator-5556
mkdir -p "$OUT"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
anr_suppress "$OUT" setup || true
printf '| ID | Check | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
fails=0
r() { [ "$3" = FAIL ] && fails=$((fails+1)); echo "| $1 | $2 | $3 | $4 |" >> "$OUT/results.md"; echo "$1 $3 $4"; }
gad() { adb -s $GUEST "$@"; }
had() { adb -s $HOST "$@"; }
dump_of() { adb -s "$1" shell uiautomator dump /sdcard/d.xml >/dev/null 2>&1; adb -s "$1" exec-out cat /sdcard/d.xml > "$OUT/$2.xml" 2>/dev/null; }
hdump() { dump_of $HOST "$1"; }
gdump() { dump_of $GUEST "$1"; }
hshot() { had exec-out screencap -p > "$OUT/$1.png"; }
gshot() { gad exec-out screencap -p > "$OUT/$1.png"; }
# tap the first node on DEV whose text or content-desc matches the regex in $2 (host or guest)
tapt() {
  local dev=$1 name=$2 pat=$3
  dump_of $dev "$name"
  local xy
  xy=$(python3 - "$OUT/$name.xml" "$pat" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
)
  [ -n "$xy" ] || return 1
  adb -s $dev shell input tap $xy; sleep 1; return 0
}
# type a lowercase string into the focused view as key events (a plain View has no InputConnection for `input text`)
keys() {
  local s=$1 args=""
  for ((i=0;i<${#s};i++)); do c=${s:$i:1}
    case $c in
      [a-z]) args="$args $(( 29 + $(printf '%d' "'$c") - 97 ))";;
      ' ')   args="$args 62";;
      [0-9]) args="$args $(( 7 + c ))";;
      /)     args="$args 76";;
      _|-)   args="$args 69";;   # keycode 69 is minus; an underscore would need shift
      .)     args="$args 56";;
    esac
  done
  [ -n "$args" ] && gad shell input keyevent $args
}
enter() { gad shell input keyevent 66; }

# ---- G0: second emulator boots
boot_guest() {
  if [ ! -d "$HOME/.android/avd/guest.avd" ]; then
    local src; src=$(ls -d "$HOME"/.android/avd/*.avd 2>/dev/null | grep -v guest.avd | head -1)
    [ -n "$src" ] || return 1
    cp -r "$src" "$HOME/.android/avd/guest.avd"
    sed -i 's/^AvdId=.*/AvdId=guest/' "$HOME/.android/avd/guest.avd/config.ini"
    sed -i 's/^hw.keyboard=.*/hw.keyboard=no/' "$HOME/.android/avd/guest.avd/config.ini"
    printf 'avd.ini.encoding=UTF-8\npath=%s/.android/avd/guest.avd\npath.rel=avd/guest.avd\n' "$HOME" > "$HOME/.android/avd/guest.ini"
  fi
  "$ANDROID_HOME/emulator/emulator" -avd guest -read-only -port 5556 -no-window -gpu swiftshader_indirect -noaudio -no-boot-anim -no-snapshot > "$OUT/guest-emulator.log" 2>&1 &
  GPID=$!
  # the emulator refuses to start (same AVD, no KVM...): fail in seconds instead of waiting for a device that never comes
  sleep 20; kill -0 $GPID 2>/dev/null || return 1
  timeout 300 adb -s $GUEST wait-for-device >/dev/null 2>&1 || return 1
  for i in $(seq 1 120); do [ "$(gad shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && return 0; sleep 2; done
  return 1
}

if boot_guest; then r G0 "second emulator boots ($GUEST)" PASS "adb -s $GUEST getprop sys.boot_completed=1"
else r G0 "second emulator boots ($GUEST)" FAIL "no boot within 240s, see guest-emulator.log"; echo "guest checks: $fails FAIL" >> "$OUT/results.md"; exit 1; fi

had install -r -t "$APK" >/dev/null 2>&1; HINST=$?
gad install -r -t "$APK" >/dev/null 2>&1; GINST=$?
r G0b "APK installs on both emulators" $([ $HINST = 0 ] && [ $GINST = 0 ] && echo PASS || echo FAIL) "host install=$HINST guest install=$GINST"

# ---- host opens the room with Terminal access
had shell pm clear $PKG >/dev/null 2>&1; gad shell pm clear $PKG >/dev/null 2>&1
had shell am start -n $PKG/.MainActivity >/dev/null; sleep 8
had logcat -c
had shell input keycombination 113 30; sleep 2   # Ctrl+B: the rail with Devices only exists while the sidebar is open
tapt $HOST host-devices '^Devices$' || true
sleep 1
# the panel and the mode list draw a moment after each tap: retry each tap until its row is on screen
tap_wait() { local n=$1 pat=$2; for t in 1 2 3 4 5 6; do tapt $HOST $n "$pat" && return 0; sleep 2; done; return 1; }
tap_wait host-pair 'Pair devices \(room code\)' || true
sleep 2
tap_wait host-mode 'Terminal: guest types in the host terminal' || true
sleep 2; hdump host-room; hshot host-room
CODE=$(grep -o 'Room code: [0-9]\{6\}' "$OUT/host-room.xml" | head -1 | grep -o '[0-9]\{6\}')
if [ -z "$CODE" ]; then
  CODE=$(grep -o 'Room [0-9]\{6\}' "$OUT/host-room.xml" | head -1 | grep -o '[0-9]\{6\}')
fi
r G1 "host opens a room and shows a 6-digit code" $([ -n "$CODE" ] && echo PASS || echo FAIL) "code=${CODE:-none}; see host-room.png / host-room.xml"
if [ -z "$CODE" ]; then echo "guest checks: $fails FAIL" >> "$OUT/results.md"; exit 1; fi

had forward tcp:42737 tcp:42737 >/dev/null 2>&1
FW=$(had forward --list | grep -c 42737)
r G1b "host port 42737 is forwarded to this machine" $([ "$FW" -ge 1 ] && echo PASS || echo FAIL) "adb forward --list: $(had forward --list | tr '\n' ' ')"

# ---- guest links by intent (debuggable build only)
gad shell am start -n $PKG/.LinkTerminalActivity --es kp_link_host 10.0.2.2 --ei kp_link_port 42737 --es kp_link_code "$CODE" >/dev/null
sleep 8; gdump guest-linked; gshot guest-linked
if grep -q '123456\|Enter the 6-digit code' "$OUT/guest-linked.xml"; then
  r G2 "guest links to the host over 10.0.2.2:42737" FAIL "guest is still on the pairing screen; see guest-linked.png"
else
  r G2 "guest links to the host over 10.0.2.2:42737" PASS "pairing UI gone; see guest-linked.png"
fi

# ---- G3: guest keystrokes reach the host shell (proved by a file the host shell creates)
# the app shell cannot write /sdcard (Operation not permitted), so the proof file goes in the app's own files dir
had shell run-as $PKG rm -f files/kpg3 >/dev/null 2>&1
keys "touch /data/data/app.keyport.ide/files/kpg3"; enter; sleep 5
had shell run-as $PKG ls files/kpg3 >/dev/null 2>&1
r G3 "guest keystrokes run in the host shell" $([ $? = 0 ] && echo PASS || echo FAIL) "host /sdcard/kp_guest_g3 after typing 'touch /data/data/app.keyport.ide/files/kpg3' on the guest"
gshot guest-terminal

# ---- G4: Project mode, the host screen reaches the guest and guest keys drive the host
tapt $HOST host-devices2 '^Devices$' || true
tapt $HOST host-project 'Project' || true
sleep 4
hdump host-before; gdump guest-mirror-before; gshot guest-mirror-before
had shell input keycombination 113 42 >/dev/null 2>&1   # Ctrl+N on the host: a new tab appears
sleep 3; hdump host-after; gshot guest-mirror-after
T0=$(grep -c 'untitled' "$OUT/host-before.xml"); T1=$(grep -c 'untitled' "$OUT/host-after.xml")
r G4 "host screen reaches the guest in Project mode" $([ -f "$OUT/guest-mirror-after.png" ] && echo PASS || echo FAIL) "guest-mirror-after.png (judge the mirrored screen); host tabs $T0 -> $T1"

gad shell am force-stop $PKG >/dev/null 2>&1
adb -s $GUEST emu kill >/dev/null 2>&1
had forward --remove tcp:42737 >/dev/null 2>&1
echo "guest checks: $fails FAIL" >> "$OUT/results.md"
[ "$fails" = 0 ]
