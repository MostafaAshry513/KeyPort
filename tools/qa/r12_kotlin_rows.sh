#!/usr/bin/env bash
# Run with qa-split.yml, script=r12_kotlin_rows.sh, a pinned APK, on its throwaway qa sshd.
# Absent-before -> live -> absent-after. The exact same two feature assertions run in all arms.
# Expected reds stay FAIL in their raw results. This driver succeeds only if both are genuine
# feature failures, with working SSH/SFTP/fixtures, and the live arm passes. No fake LSP server.
APK=$(realpath "$1"); ROOT=$(mkdir -p "${2:-kotlin-out}" && realpath "${2:-kotlin-out}")
PKG=app.keyport.ide
adb wait-for-device; adb root; adb wait-for-device
# The source starts logcat and defines helpers, then returns before its TS/Go setup.
R12_HELPERS_ONLY=1 source "$(dirname "$0")/r12_rows.sh" "$APK" "$ROOT/setup"
trap 'kill "$LCPID" 2>/dev/null || true; if [ -f /home/qa/.local/bin/kotlin-language-server.disabled ]; then sudo mv /home/qa/.local/bin/kotlin-language-server.disabled /home/qa/.local/bin/kotlin-language-server; fi' EXIT
adb install -r -t "$APK" > "$ROOT/install.log" 2>&1 || exit 2
for setting in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global "$setting" 0; done
# Pinned release and checksum: fwcd/kotlin-language-server 1.3.13/server.zip.
curl -fLsS --retry 2 https://github.com/fwcd/kotlin-language-server/releases/download/1.3.13/server.zip -o "$ROOT/server.zip" || exit 2
printf '%s  %s\n' 4fe7d71d087b307c7869036171bd9d8c6a4284cd7c25b89098b0a24eb2d9b6d2 "$ROOT/server.zip" | sha256sum -c - > "$ROOT/checksum.txt" || exit 2
sudo mkdir -p /home/qa/kls /home/qa/.local/bin
sudo unzip -oq "$ROOT/server.zip" -d /home/qa/kls
sudo chown -R qa:qa /home/qa/kls /home/qa/.local
sudo -u qa tee /home/qa/.local/bin/kotlin-language-server > /dev/null <<'WRAPPER'
#!/usr/bin/env bash
printf '%s pid=%s\n' "$(date -u +%FT%TZ)" "$$" >> /home/qa/kotlin-launches.log
exec /home/qa/kls/server/bin/kotlin-language-server 2>>/home/qa/kotlin-stderr.log
WRAPPER
sudo chmod +x /home/qa/.local/bin/kotlin-language-server
sudo -u qa touch /home/qa/kotlin-launches.log /home/qa/kotlin-stderr.log
# No build tool or dependency download needed: cross-file source lookup and an unmistakable type error.
# Extra stdlib-resolution diagnostics are recorded, not mistaken for the planted diagnostic.
sudo -u qa sh -c 'printf "rootProject.name = \"r12-kotlin\"\n" > /home/qa/settings.gradle.kts'
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$ROOT/results.md"
ALL_OK=1
for mode in absent-before live absent-after; do
  kill "$LCPID" 2>/dev/null || true
  OUT="$ROOT/$mode"; mkdir -p "$OUT"
  printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
  adb shell am force-stop "$PKG"
  # Clear process-owned diagnostics, document tabs, editor state and persisted sessions on every arm.
  adb shell pm clear "$PKG" > "$OUT/pm-clear.txt"
  sudo pkill -u qa -f 'org.javacs.kt.MainKt' || true
  launcher=/home/qa/.local/bin/kotlin-language-server
  if [ "$mode" = live ]; then sudo mv "$launcher.disabled" "$launcher"; else [ ! -f "$launcher" ] || sudo mv "$launcher" "$launcher.disabled"; fi
  PRESENT=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/.local/bin"; command -v kotlin-language-server || true')
  printf '%s\n' "mode=$mode command-v=$PRESENT" > "$OUT/server-state.txt"
  sudo pgrep -u qa -af 'org.javacs.kt.MainKt' >> "$OUT/server-state.txt" || true
  if { [ "$mode" = live ] && [ -z "$PRESENT" ]; } || { [ "$mode" != live ] && [ -n "$PRESENT" ]; }; then echo 'wrong server presence state' >> "$OUT/server-state.txt"; exit 2; fi
  sudo -u qa sh -c 'printf "fun kpR12Add(a: Int, b: Int): Int = a + b\n" > /home/qa/KpR12Target.kt
printf "fun main() {\n    val broken: Int = \"kp-r12-type-error\"\n    val total = kpR12Add(1, 2)\n    println(total)\n}\n" > /home/qa/KpR12Main.kt'
  cp /home/qa/KpR12{Main,Target}.kt "$OUT/"
  LAUNCH0=$(wc -l < /home/qa/kotlin-launches.log)
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
  fresh; palcmd "Terminal: Show SSH Public Key"; sleep 6; ctrl grave
  PUB=""
  for i in $(seq 1 30); do PUB=$(adb shell run-as "$PKG" cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//'); [ -z "$PUB" ] || break; sleep 1; done
  if [ -z "$PUB" ]; then res R12-KT-PRE 'SSH key generated' 0 'missing app key'; exit 2; fi
  printf '%s\n' "$PUB" | sudo -u qa tee /home/qa/.ssh/authorized_keys > /dev/null
  sudo chmod 600 /home/qa/.ssh/authorized_keys
  palcmd "Terminal: SSH connect"; txt 'qa@10.0.2.2'; key enter
  if ! logwait 'ssh: shell open' 40; then res R12-KT-PRE 'SSH shell open' 0 'SSH setup failed, not a negative control'; exit 2; fi
  line exit; sleep 2
  # rfile is a helper defined after the original source's early return, so define it locally.
  # Ctrl+Shift+R only routes to the remote palette while focus is the editor (MainActivity.kt:1939), and closing
  # the SSH shell leaves focus in the terminal, so put it back first. r12_rows.sh gets this for free from the
  # fresh() it calls before every rfile; this arm has to do it explicitly.
  # v3: v2's tapup was aimed at a screen with no editor on it - the arm's only tab is Welcome, so the tap
  # landed on empty space and focus stayed in the terminal (logcat: "dpad-key code=20 focus=TERMINAL", and no
  # PALETTE line at all). fresh restarts the app without pm clear, so the SSH prefs survive and focus comes
  # back as EDITOR; this is exactly what the TypeScript rows do before their rfile.
  fresh; cshift r; sleep 4; txt KpR12Main.kt; sleep 1; key down; key enter; sleep 8
  # Use dynamic editor bounds instead of the portrait-only tapup coordinate.
  size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1)
  adb shell input tap "$(( ${size%x*} / 2 ))" "$(( ${size#*x} / 2 ))"
  goto 3; rights 18
  texts source-before > "$OUT/source-text.txt"
  SRC=$(grep -cE 'text="(● )?KpR12Main\.kt"' "$OUT/source-before.xml" || true)
  TARGET0=$(grep -cE 'text="(● )?KpR12Target\.kt"' "$OUT/source-before.xml" || true)
  res R12-KT-PRE 'SSH and SFTP fixture open, target tab absent at start' "$([ "$SRC" -ge 1 ] && [ "$TARGET0" = 0 ] && echo 1 || echo 0)" "source-tabs=$SRC target-tabs=$TARGET0; pm-clear.txt; server-state.txt"
  [ "$SRC" -ge 1 ] && [ "$TARGET0" = 0 ] || exit 2
  # Same F12 assertion as TS: another remote file must open at its exact definition line.
  adb shell input keyevent 142
  adb shell dumpsys window windows > "$OUT/definition-windows.txt"
  DEF=0; DL=''; DH=0
  for i in $(seq 1 18); do
    texts definition > /dev/null
    DH=$(grep -cE 'text="(● )?KpR12Target\.kt"' "$OUT/definition.xml" || true)
    DL=$(grep -oE 'Ln [0-9]+, Col [0-9]+' "$OUT/definition.xml" | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/')
    if [ "$DH" -ge 1 ] && [ "$DL" = 1 ]; then DEF=1; break; fi
    sleep 2
  done
  shot definition
  res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' "$DEF" "target-tabs=$DH line=${DL:-none}; $([ "$DEF" = 1 ] && echo 'definition returned' || echo 'No definition returned: target tab absent or wrong line')"
  # Return to source if F12 succeeded so diagnostics are tested on the broken file, not target.
  if [ "$DEF" = 1 ]; then ctrl w; sleep 2; fi
  DIAG=0
  for i in $(seq 1 15); do
    cshift m; sleep 2; texts problems > /dev/null
    if python3 "$(dirname "$0")/r12_kotlin_assert.py" diagnostic "$OUT/problems.xml"; then DIAG=1; break; fi
    key esc; sleep 2
  done
  shot problems
  res R12-KT-DIAG 'Kotlin line-2 type mismatch in Problems' "$DIAG" "$([ "$DIAG" = 1 ] && echo 'diagnostic returned: Type mismatch at line 2' || echo 'No Kotlin diagnostic returned: line-2 type mismatch absent')"
  LAUNCH1=$(wc -l < /home/qa/kotlin-launches.log)
  cp /home/qa/kotlin-launches.log /home/qa/kotlin-stderr.log "$OUT/"
  printf 'launches-before=%s launches-after=%s\n' "$LAUNCH0" "$LAUNCH1" >> "$OUT/server-state.txt"
  # Preserve missing-server toast as an observation only. It is NOT either feature assertion.
  grep -iE 'not installed on the server|Language server failed to start|kotlin-language-server|No definition found' "$OUT/logcat-full.txt" > "$OUT/missing-server-observation.txt" || true
  python3 "$(dirname "$0")/r12_kotlin_assert.py" arm "$mode" "$OUT/results.md" "$LAUNCH0" "$LAUNCH1" > "$OUT/control-verdict.txt" || ALL_OK=0
  kill "$LCPID" 2>/dev/null || true
  cat "$OUT/results.md" >> "$ROOT/results.md"
done
[ "$ALL_OK" = 1 ]
