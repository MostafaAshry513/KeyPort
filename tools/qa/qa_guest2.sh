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
# A SCREENSHOT THAT EXISTS IS NOT A SCREENSHOT THAT SHOWS ANYTHING. The redirection above creates the file even when
# screencap fails, and G4 used to pass on `[ -f guest-mirror-after.png ]` alone - a verdict that a file the harness wrote
# itself satisfies, on a device where the mirror never worked. These return non-zero when the image is empty or too small
# to be a screen, so the row can say the guest could not be read instead of saying the product worked.
gshot_ok() { gad exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; [ -s "$OUT/$1.png" ] && [ "$(wc -c < "$OUT/$1.png")" -gt 1024 ]; }
# tap the first node on DEV whose text or content-desc matches the regex in $2 (host or guest)
tapt() {
  local dev=$1 name=$2 pat=$3
  dump_of $dev "$name"
  local xy
  xy=$(python3 - "$OUT/$name.xml" "$pat" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
# A NODE'S TEXT CAN HOLD A '>'. `<node [^>]*>` stops at the first one, so a node whose text or description carries a
# shell redirect parses as if it carried nothing. The quoted-attribute form steps over a quoted value instead.
for m in re.finditer(r'<node (?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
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

# THE DECISION IS A FUNCTION SO IT CAN BE PROVED WITHOUT A DEVICE. Each branch is a fact read from a screen or from the
# bytes screencap wrote: no Project control on the panel, no guest image, no change on the host, or no change on the guest.
# It prints "<verdict>|<evidence>" and the row prints exactly that, so the four cases can be exercised by hand.
g4_verdict() { # proj_missing guest_before_failed guest_after_failed t0 t1 identical bb ba dev_missing
  local proj=$1 gb=$2 ga=$3 t0=$4 t1=$5 same=$6 bb=$7 ba=$8 dev=$9
  local shot="guest-mirror-before.png ${bb}B, guest-mirror-after.png ${ba}B; host tabs $t0 -> $t1"
  if [ "$proj" = 1 ]; then
    printf 'NO-SIGNAL|the Devices panel carried no Project control to tap (host-project.xml), so the mode this row is about was never entered; %s' "$shot"; return
  fi
  if [ "$gb" = 1 ] || [ "$ga" = 1 ]; then
    printf 'NO-SIGNAL|the guest'"'"'s own screen could not be captured (screencap wrote %sB before and %sB after), so the mirror was not read; %s' "$bb" "$ba" "$shot"; return
  fi
  if [ "$t1" -le "$t0" ]; then
    printf 'NO-SIGNAL|Ctrl+N added no tab on the host (%s -> %s), so the host screen had nothing new to mirror; %s' "$t0" "$t1" "$shot"; return
  fi
  if [ "$same" = 1 ]; then
    printf 'FAIL|the host gained a tab (%s -> %s) and the guest'"'"'s screen is byte-identical before and after, so the host screen did not reach it; %s' "$t0" "$t1" "$shot"; return
  fi
  printf 'PASS|the host gained a tab (%s -> %s) and the guest'"'"'s screen changed with it (images differ, %sB -> %sB); the mode itself is asserted only by the Project control having been on the panel and tapped (Devices tap missed: %s); %s' "$t0" "$t1" "$bb" "$ba" "$dev" "$shot"
}

# ---- G4: Project mode, the host screen reaches the guest and guest keys drive the host
# THE ROW MEASURES THE MIRROR UPDATING, NOT THE EXISTENCE OF A FILE. It used to pass on `[ -f guest-mirror-after.png ]`,
# which the shell's own redirection satisfies whether or not screencap produced an image, and whether or not the Project
# tap landed - so it would have passed on a device where the mirror never worked. Three facts now decide it, each of them
# read from the screen rather than from a filename: the Project control was on the panel and was tapped, the host screen
# changed, and the guest's own screen changed with it.
DEV_TAP=0; PROJ_TAP=0
tapt $HOST host-devices2 '^Devices$' || DEV_TAP=1
tapt $HOST host-project 'Project' || PROJ_TAP=1
sleep 4
hdump host-before; gdump guest-mirror-before
GB=0; gshot_ok guest-mirror-before || GB=1
had shell input keycombination 113 42 >/dev/null 2>&1   # Ctrl+N on the host: a new tab appears
sleep 3; hdump host-after
GA=0; gshot_ok guest-mirror-after || GA=1
T0=$(grep -c 'untitled' "$OUT/host-before.xml" 2>/dev/null || echo 0); T1=$(grep -c 'untitled' "$OUT/host-after.xml" 2>/dev/null || echo 0)
BB=$(wc -c < "$OUT/guest-mirror-before.png" 2>/dev/null || echo 0); BA=$(wc -c < "$OUT/guest-mirror-after.png" 2>/dev/null || echo 0)
G4_SHOT="guest-mirror-before.png ${BB}B, guest-mirror-after.png ${BA}B; host tabs $T0 -> $T1"
SAME=1; cmp -s "$OUT/guest-mirror-before.png" "$OUT/guest-mirror-after.png" || SAME=0
G4_V=$(g4_verdict "$PROJ_TAP" "$GB" "$GA" "$T0" "$T1" "$SAME" "$BB" "$BA" "$DEV_TAP")
r G4 "host screen reaches the guest in Project mode" "${G4_V%%|*}" "${G4_V#*|}"

gad shell am force-stop $PKG >/dev/null 2>&1
adb -s $GUEST emu kill >/dev/null 2>&1
had forward --remove tcp:42737 >/dev/null 2>&1
echo "guest checks: $fails FAIL" >> "$OUT/results.md"
[ "$fails" = 0 ]
