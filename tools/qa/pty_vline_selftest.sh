#!/usr/bin/env bash
# pty_vline_selftest.sh - proves vline() only lets a row measure what actually arrived, in three worlds, with no device.
#
# The subject is pty_rows.sh's own vline(), sourced with PTY_HELPERS_ONLY=1, against a fake adb that decides what the
# terminal echoes. This is the case that failed in the field: run 48776342904 lost the leading "e" of "echo first", the
# shell ran "cho first", and PTY0b reported a FAIL about the terminal. The world that reproduces it must now come out
# NO-SIGNAL about the injection instead.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
mkdir -p "$OUT/bin"
STATE="$OUT/typed"; : > "$STATE"
MODE="$OUT/mode"; echo exact > "$MODE"
# THE PROMPT IS A PARAMETER BECAUSE THE DEVICE HAS MORE THAN ONE SHAPE OF IT. The fake used to hardcode 'keyport$' plus a
# space and nothing else, which is how a fixture that always had a space after the marker went on passing while the
# device, which has no space when nothing has been typed, refused every converted row on run 48962848476.
# PAYLOAD kind=synthetic assumption="the device draws the idle prompt as the bare marker 'keyport$' with no trailing space and nothing after it (run 48962848476's PTY0b.xml, which refused all eight converted rows because the old strip needed the space)"
PROMPT="$OUT/prompt"; printf '%s' 'keyport$' > "$PROMPT"

# A FAKE DEVICE: `input text` appends what the terminal echoes (which the mode can corrupt), a dump renders the pane node
# with the current input line in content-desc and text="" - the shape run 48951416345's PTY0b.xml had - and every other
# adb call is a no-op that succeeds.
# PAYLOAD kind=synthetic assumption="the pane publishes its whole screen in content-desc with an empty text attribute, wraps at 48 columns, and ends an idle line at the marker with no trailing space - width 48 and the wrap from run 48969726021's PTY0b.xml, the idle line from run 48962848476; this payload is a program, so the lint can require this sentence but cannot measure its geometry"
cat > "$OUT/bin/adb" <<'FAKE'
#!/usr/bin/env bash
mode=$(cat "$MODE"); state="$STATE"; tries="$OUT/tries"
case "$*" in
  "shell input text "*)
    n=$(( $(cat "$tries" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$tries"
    all="$*"; t=${all#shell input text }; t=${t//\'/}; t=${t//%s/ }
    case "$mode" in
      drop-first) [ "$n" = 1 ] && t=${t#?} ;;
      drop-always) t=${t#?} ;;   # the transport loses a character every time, so a repair cannot save it
      drop-last)  [ "$n" = 1 ] && t=${t%?} ;;
      scramble)   [ "$n" = 1 ] && t=${t//echo/ecoh} ;;   # the shell echoes something that is not what was sent
      scramble-always) t=${t//echo/ecoh} ;;             # every attempt, so the repair cannot rescue it
    esac
    printf '%s' "$t" >> "$state" ;;
  "shell input keyevent 66") printf 'enter\n' >> "$OUT/submitted" ;;
  "shell input keyevent "*)
    # BACKSPACE IS MODELLED BECAUSE THE REPAIR DEPENDS ON IT. vline clears a mangled line with one burst of 67s and sends
    # the command again; a fake that ignored the burst would keep the mangled text, and no case here could tell a working
    # repair from a broken one - which is the shape of a self-test that cannot fail.
    ks=${*#shell input keyevent }; b=0
    for k in $ks; do [ "$k" = 67 ] && b=$((b + 1)); done
    if [ "$b" -gt 0 ]; then s2=$(cat "$state"); if [ "${#s2}" -gt "$b" ]; then printf '%s' "${s2:0:$((${#s2} - b))}" > "$state"; else : > "$state"; fi; fi ;;
  shell\ uiautomator\ dump*) : ;;
  exec-out\ cat*)
    p=$(cat "$PROMPT" 2>/dev/null); s=$(cat "$state")
    if [ "$mode" = nodump ]; then exit 1; fi
    if [ "$mode" = nonode ]; then
      printf '%s' "<hierarchy><node class=\"android.widget.TextView\" text=\"KeyPort\" content-desc=\"\" bounds=\"[0,0][1,1]\" /></hierarchy>"; exit 0
    fi
    if [ "$mode" = absent ]; then desc=""
    else
      # THE TERMINAL WRAPS, AND THE DUMP SHOWS THE WRAP. Run 48969726021's PTY0b.xml carries the input line as
      # "keyport$ echo first > /sdcard/Download/pty0" followed by "b.txt", so a reader that takes the last line alone
      # reads a fragment of the command the row just typed and refuses it as foreign text. The fixture wraps at the same
      # 48 columns, because a fake that renders one long line can never reproduce that.
      if [ -z "$s" ]; then line="$p"; else line="$p $s"; fi
      desc="KeyPort shell: BusyBox ash, tty /dev/pts/0"
      while IFS= read -r seg; do desc="$desc&#10;$seg"; done < <(printf '%s\n' "$line" | fold -w 48)
    fi
    # THE IDLE LINE HAS NO TRAILING SPACE ON THE DEVICE: run 48962848476's PTY0b.xml ends "...&#10;keyport$" and its
    # content-desc is the attribute that answers, with text="". Both facts are rendered here because both decided that run.
    printf '%s' "<hierarchy><node class=\"app.keyport.ide.TerminalPane\" text=\"\" content-desc=\"$desc\" bounds=\"[0,0][1,1]\" /></hierarchy>" ;;
  shell\ pidof*) : ;;
  # THE CERTIFIED DUMP'S PROTOCOL, SERVED BY THE FAKE. pty_rows.sh reads through lib/dump.inc.sh:139 now, and that
  # reader takes a device clock before the dump (shell date +%s), deletes the device file, requires uiautomator to exit
  # 0 with output, compares the file's mtime against that clock, and only then cats it. A fake that answered none of
  # those made every dump fail certification, so this fixture spent its wall inside the reader's retries and stopped
  # being flippable at all - which is how it arrived here.
  shell\ rm\ -f*) : ;;
  shell\ date\ +%s*) printf '%s\n' "$(date +%s)" ;;
  shell\ uiautomator\ dump*) printf 'UI hierchary dumped to: /sdcard/u.xml\n' ;;
  shell\ stat\ -c\ %Y*) printf '%s\n' "$(date +%s)" ;;
  *) : ;;
esac
exit 0
FAKE
chmod +x "$OUT/bin/adb"
export PATH="$OUT/bin:$PATH" STATE MODE OUT PROMPT

# THE LIBRARY THE SUBJECT TYPES THROUGH IS SOURCED HERE, NOT ONLY THROUGH pty_rows.sh. pty_rows.sh sources
# lib/type_verified.inc.sh AFTER its helper guard, so under PTY_HELPERS_ONLY=1 that line never runs - and this fixture
# then read $TV_ATTEMPT and $TV_WHY, which only that library assigns. The unassigned-reads check caught it as two names
# read with nothing in the script or its libs assigning them, which is the same defect the row-side checks exist for,
# one level down: a fixture reading a value nothing in its own run sets.
# THE READER IS THE CALLER'S TO SUPPLY, and this fixture is the caller: the library refuses to type without one. vline()
# sets it too, but the fixture states it here so the script carries the contract it relies on rather than borrowing it
# from a function body twenty lines into another file.
TV_READER=tv_term_input
# THE FIXTURE'S WAITS ARE THE DEVICE'S, AND THERE IS NO DEVICE HERE. TV_SETTLE and TV_REREAD are the library's
# device-paced pauses; at their defaults this file took 92s before the certified dump arrived and over 118s after,
# because the fake adb answered none of the reader's four calls and every dump went through its retries. A subject that
# long is a subject that runs past the mutation harness's wall on a loaded gate, and the harness then reports it as one
# that could not be made to fail - which is exactly how it arrived. Zeroed here, where the device is a shell script.
TV_SETTLE=0 TV_REREAD=0
export TV_SETTLE TV_REREAD
. "$(cd "$(dirname "$0")" && pwd)/lib/type_verified.inc.sh"

# pty_rows.sh reads $1 as the APK and $2 as the output dir before the helper guard, so the source call carries both:
# an APK placeholder, and this test's own OUT, or the helpers would write their dumps somewhere else.
# EXPORTED, THEN SOURCED PLAINLY. Written as one env-prefixed source line, this call was invisible to every reader that
# looks for `. <path>` - helper_defs_check reported vline and idle_wait as "called here but defined in another script",
# which is exactly what it says about a script that really does call a helper it never sources. The prefix is what made
# a correct line look like a broken one.
export PTY_HELPERS_ONLY=1 PKG=app.keyport.ide OUT="$OUT"
. "$HERE/pty_rows.sh" placeholder-apk "$OUT"

fails=0
cases=0
check() { if [ "$2" = 1 ]; then printf '  PASS  %s\n' "$1"; else printf '  FAIL  %s   [%s]\n' "$1" "${3:-}"; fails=$((fails+1)); fi; cases=$((cases+1)); }
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo "$1"; }

# PAYLOAD kind=synthetic assumption="the fixture's default prompt is the device's idle shape, the bare marker with nothing after it, so every case starts where a real shell starts"
reset() { : > "$STATE"; rm -f "$OUT/tries"; echo "$1" > "$MODE"; printf '%s' "${2:-keyport$}" > "$PROMPT"; }

# 0. THE STATE EVERY vline() CALL STARTS FROM: a shell sitting at a fresh prompt, which the device renders as 'keyport$'
#    with nothing after it. Run 48962848476 refused all eight converted rows here, because the old strip needed a space
#    after the marker and this line has none. The row must type and measure on the first attempt.
reset exact
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ]; } && ok=1 || ok=0
check 'a bare prompt with no trailing space still lets the row type, attempt 1' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none}"

# 0a2. A COMMAND LONGER THAN THE PANE IS WIDE. The device wraps at about 48 columns, so the input line arrives as two
#      visual lines and the last of them is a fragment of the command itself. Run 48969726021 failed seven converted rows
#      exactly here - the cell named 'b.txt' and 'txt', the tails of the commands they had just typed.
reset exact
vline "echo wrapped > /sdcard/Download/pty0b-long-name.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ] && [ "$(cat "$STATE")" = "echo wrapped > /sdcard/Download/pty0b-long-name.txt" ]; } && ok=1 || ok=0
check 'a command that wraps across visual lines still measures' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none}"

# 0a3. AND THE SAME WRAPPED LINE READS AS BUSY, NOT IDLE: the reconstructed input line is not empty.
reset exact
printf '%s' 'echo wrapped > /sdcard/Download/pty0b-long-name.txt' > "$STATE"
tv_term_idle busywrap >/dev/null; rc=$?
{ [ "$rc" = 1 ]; } && ok=1 || ok=0
check 'a wrapped command reads as busy, not idle' "$ok" "rc=$rc"

# 0b. THE SAME STARTING STATE, WITH THE DELIVERY BROKEN: the refusal must name what arrived, not the prompt it could not
#     strip. This is the field case with the device's own rendering.
reset drop-always
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && [ -n "$TV_WHY" ]; } && ok=1 || ok=0
check 'from a bare prompt, a lost leading character is refused with a reason' "$ok" "rc=$rc why=${TV_WHY:-none}"

# The access test has to withhold Enter on the very command that went wrong in solo 48988210479.
want='ls /sdcard/Documents/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1'
reset drop-always; : > "$OUT/submitted"
vline "$want"; rc=$?
{ [ "$rc" = 1 ] && [ "$TV_LAST" = "${want#?}" ] && [ ! -s "$OUT/submitted" ]; } && ok=1 || ok=0
check 'a dropped leading l is named and the storage command is not submitted' "$(sab "$ok")" "rc=$rc why=${TV_WHY:-none}"
# A DELIVERY BROKEN ONCE IS THE HELPER'S TO REPAIR. Run 50454143448 delivered 'ceho first' for 'echo first', the row read
# it as NO-SIGNAL, and the terminal was never measured; the helper now clears the line and sends again. The cases above are
# the other half: broken EVERY time still refuses, so this is a retry and not a pass.
reset drop-first; : > "$OUT/submitted"
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_LAST" = "echo first > /sdcard/Download/pty0b.txt" ] && [ "$(cat "$OUT/submitted")" = enter ]; } && ok=1 || ok=0
check 'a delivery broken once is cleared and sent again, and the command is submitted whole' "$ok" "rc=$rc why=${TV_WHY:-none} last=${TV_LAST:-none}"

reset exact; : > "$OUT/submitted"
vline "$want"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_LAST" = "$want" ] && [ "$(cat "$OUT/submitted")" = enter ]; } && ok=1 || ok=0
check 'the same storage command, echoed in full across a wrap, is submitted once' "$(sab "$ok")" "rc=$rc why=${TV_WHY:-none}"

# 0c. THE GENERAL ANDROID PROMPT SHAPE, which the old idle regex could never accept: 'generic_x86:/ $'.
reset exact 'generic_x86:/ $'
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ]; } && ok=1 || ok=0
check 'a prompt with a space before the marker strips and the row types' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none}"

# 0d. A ROOT PROMPT ENDS IN '#', and nothing in this file may assume '$'.
reset exact 'root@localhost:/data/local/tmp #'
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ]; } && ok=1 || ok=0
check 'a root # prompt strips and the row types' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none}"

# 0e. NO PANE NODE AT ALL. The row must say the product published nothing, not that a keystroke went missing - the two
#     sentences are the whole point of carrying the attribute class out of the reader.
reset nonode
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$TV_WHY" | grep -q 'no TerminalPane node' && ! printf '%s' "$TV_WHY" | grep -q 'did not type'; } && ok=1 || ok=0
check 'no pane node in the dump is named as a hole in the product' "$ok" "rc=$rc why=${TV_WHY:-none}"

# 0f. THE NODE IS THERE AND PUBLISHED NO TEXT - a different sentence from 0e, and a different one again from an empty
#     input line.
reset absent
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$TV_WHY" | grep -q 'published no text' && ! printf '%s' "$TV_WHY" | grep -q 'did not type'; } && ok=1 || ok=0
check 'a pane node with no text is named as unreadable, not as empty' "$ok" "rc=$rc why=${TV_WHY:-none}"

# 0f2. NO DUMP AT ALL is the harness's own failure and must not be reported as a finding about the product: a dump that
#      was never written says nothing was read.
reset nodump
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$TV_WHY" | grep -q 'never written' && ! printf '%s' "$TV_WHY" | grep -q 'did not type'; } && ok=1 || ok=0
check 'a dump that was never written says so, not that the product published nothing' "$ok" "rc=$rc why=${TV_WHY:-none}"

# 0g. THE CONTROL FOR THE FIX ITSELF: a prompt rendered with a trailing space, which is what the old fixture always had,
#     must still measure. A strip that only worked on the new shape would be a narrowed reader.
reset exact 'keyport$ '
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ]; } && ok=1 || ok=0
check 'the old prompt shape still measures, so the fix did not narrow the reader' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none}"

# 0h. A COMMAND THAT CONTAINS THE PROMPT MARKER. The strip is anchored on the FIRST marker, so '$HOME' survives it; a
#     greedy strip to the last '$' would leave 'HOME' and the row would refuse a command it had delivered perfectly.
reset exact
vline 'echo $HOME'; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ] && [ "$(cat "$STATE")" = 'echo $HOME' ]; } && ok=1 || ok=0
check 'a command holding $HOME comes back whole' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT state=$(cat "$STATE")"

# 0i. A COMMAND HOLDING A QUOTED '#', asked of the reader rather than of the transport: tv_send strips single quotes before
#     adb sees them, so the line is fed to strip_prompt directly. A greedy strip would cut at that '#' and the input line
#     would read as '.
# PAYLOAD kind=synthetic assumption="a line holding a quoted '#' is asked of the reader directly rather than typed, because the transport strips single quotes before adb sees them; the case is about the strip, not about how the device renders that command"
got=$(strip_prompt "keyport$ echo '#'"); want="echo '#'"
{ [ "$got" = "$want" ]; } && ok=1 || ok=0
check "a command holding a quoted # is not cut at the #" "$ok" "got=[$got]"

# 1. WHAT ARRIVED IS WHAT WAS SENT: the row may measure, on the first attempt.
reset exact
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ]; } && ok=1 || ok=0
check 'a clean delivery lets the row measure, attempt 1' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none} xml=$(head -c 200 "$OUT/tvterm.xml" 2>/dev/null)"

# 2. THE FIELD CASE: the leading character never arrives, EVERY time. This must NOT be a verdict about the terminal, and
#    it must not become one by retrying either - the repair case above proves a single mangle is fixed, so what is left to
#    prove here is that a transport which mangles every attempt still refuses.
reset drop-always
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && [ -n "$TV_WHY" ]; } && ok=1 || ok=0
check 'a lost leading character is refused, with a reason the cell can print' "$ok" "rc=$rc why=${TV_WHY:-none}"

# 3. A PARTIAL DELIVERY IS COMPLETED, NOT DOUBLED: the last character is missing, the retry sends only that, and the
#    shell ends up holding the command exactly once.
reset drop-last
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 2 ] && [ "$(cat "$STATE")" = "echo first > /sdcard/Download/pty0b.txt" ]; } && ok=1 || ok=0
check 'a partial delivery is completed on attempt 2, once' "$ok" "rc=$rc attempt=$TV_ATTEMPT state=$(cat "$STATE")"

# 3b. THE ECHO COMES BACK DIFFERENT, NOT MISSING: a shell that received something other than what was typed. This is the
#     case that reads the comparison itself - a helper that only checks "did anything arrive" passes it.
reset scramble-always
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && [ -n "$TV_WHY" ]; } && ok=1 || ok=0
check 'an echo that differs from what was typed is refused' "$ok" "rc=$rc why=${TV_WHY:-none} state=$(cat "$STATE")"

# 0j-0l. THE IDLE QUESTION HAS THREE ANSWERS, and the third is the one that keeps a PASS off an unreadable screen. A pane
#      that could not be read is not a shell sitting at a prompt: without the third answer PTY6 and PTY8 would report the
#      interrupt landed on a screen nobody could read.
reset nonode
tv_term_idle nonode >/dev/null; rc=$?
{ [ "$rc" = 2 ]; } && ok=1 || ok=0
check 'no pane node is "could not look" (2), not idle' "$ok" "rc=$rc"

reset absent
tv_term_idle absent >/dev/null; rc=$?
{ [ "$rc" = 2 ]; } && ok=1 || ok=0
check 'a pane node with no text is "could not look" (2), not idle' "$ok" "rc=$rc"

# 0l. A COMMAND ENDING IN THE MARKER IS BUSY, NOT IDLE: the stripped line is 'echo $', which is not empty.
reset exact 'keyport$'
printf '%s' 'echo $' > "$STATE"
tv_term_idle busy >/dev/null; rc=$?
{ [ "$rc" = 1 ]; } && ok=1 || ok=0
check 'a command ending in the marker does not read as idle' "$ok" "rc=$rc"

# 4-5. THE INTERRUPT'S STATE, NOT A TYPED LINE: the shell is idle only when the pane's last line is a bare prompt. The
#      world where a command is still on the line must not read as idle, or PTY6 would type its marker into a shell that
#      is still sleeping and blame the interrupt.
reset exact
idle_wait w1 2 && rc=0 || rc=1
{ [ "$rc" = 0 ]; } && ok=1 || ok=0
check 'an empty input line after the prompt reads as idle' "$ok" "rc=$rc last=$(tv_term_input)"

printf '%s' "sleep 30" > "$STATE"
idle_wait w2 2 && rc=0 || rc=1
{ [ "$rc" = 1 ]; } && ok=1 || ok=0
check 'a command still on the line does not read as idle' "$ok" "rc=$rc last=$(tv_term_input)"

printf 'pty vline self-test: %d passed, %d failed\n' "$((cases-fails))" "$fails"
[ "$fails" = 0 ]
