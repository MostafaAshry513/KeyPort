# ime.inc.sh - the one copy of "make the soft keyboard appear, and say whether it did".
#
# WHY THIS EXISTS. Four scripts need the soft IME up and none of them raised it: completion_ime_rows, bracket_rows,
# arabic_ime_rows and merged_flip_rows each define imeup() and read it, and on the box's twelve-script run all four
# reported the keyboard down - twelve product FAILs in bracket_rows alone - while the emulator was pinned exactly the way
# the three CI workflows pin theirs (hw.keyboard=no). fold_mc_rows.sh is the one script that does it right, with
# `settings put secure show_ime_with_hard_keyboard 1` at four places, and that is the shape this makes available as one
# line instead of four copies that drift.
#
# WHAT IT DOES NOT DO: it does not decide a verdict. It raises the keyboard and returns a reason; the caller decides
# whether that becomes a NO-SIGNAL row, which is the same split as row_precondition.inc.sh.
#
# THE READER IS THE CALLER'S OWN imeup(). Every script here already has one, and a second definition in this file would
# shadow it silently - the defect this tree has paid for three times - so this file calls imeup and defines no reader.
ime_ensure_up() { # [raise-command ...] : 0 when the IME is up, 1 with the reason on stdout when it is not
  adb shell settings put secure show_ime_with_hard_keyboard 1 >/dev/null 2>&1
  if [ "$#" -gt 0 ]; then "$@" >/dev/null 2>&1 || true; fi
  local i
  for i in 1 2 3; do imeup && return 0; sleep 1; done
  printf 'the soft IME did not come up: show_ime_with_hard_keyboard reads %s and dumpsys reports %s' \
    "$(adb shell settings get secure show_ime_with_hard_keyboard 2>/dev/null | tr -d '\r')" \
    "$(adb shell dumpsys input_method 2>/dev/null | grep -o 'mInputShown=[a-z]*' | head -1)"
  return 1
}
