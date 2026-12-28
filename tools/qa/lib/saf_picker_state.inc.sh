# saf_picker_state.inc.sh - what the system tree picker's screen actually is, in three states that are not one.
#
# WHY THIS IS A LIB AND NOT A SENTENCE IN THE ROW. On 2026-12-28 a folder leg read the picker for twenty minutes looking
# for its fixture in "its Downloads listing" - and there was no listing. Android 11+ refuses Download, Documents and the
# root of internal storage as a tree, and the picker says so on the screen ("Can't use this folder / To protect your
# privacy, choose another folder") instead of drawing the folder's contents. The row had one word for two different
# facts: a folder that is not in a list, and a list that was never drawn. The diagnosis went looking in MediaStore for a
# folder the OS had refused to show. Absence and refusal send a reader to different places, so they get different states.
#
# THE STATES
#   REFUSED   the screen carries the OS's refusal sentence: the picker is standing on a location it will not grant, and
#             nothing was listed. This is recoverable - the picker opens where it last was, so a run that granted from
#             Download can reopen inside it - and the caller backs out of it before deciding anything.
#   ABSENT    the picker's own window is up and it is a listing, and the name the row needs is not in it.
#   NOT-READ  no picker listing was obtained at all: the file is missing or empty, the window belongs to another package,
#             or the dump carries neither a listing nor a refusal.
#
# WHAT IT DOES NOT DECIDE. Whether REFUSED is a stop or a waypoint, and what a row writes for each state: that is the
# caller's, because it differs by row - this file only says what the screen is.
#
# THE REFUSAL IS MATCHED AS TEXT, NOT AS A RESOURCE ID. DocumentsUI's refusal is a string; its id is not stable across
# images, and a resource-id match would report NOT-READ on every image that renamed it. The strings below are the ones
# the emulator image on this tree draws, and a state that matches none of them is NOT-READ rather than a guess.
# THE APOSTROPHE HAS THREE SPELLINGS AND ALL THREE ARE THE SAME SENTENCE. A uiautomator dump escapes it as &apos;, a
# build may draw the curly one, and a reader that matched only the plain form would call the refusal screen NOT-READ on
# the image that matters. This is the same reason the rows elsewhere write "Don.t show this again" with a dot.
PICKER_REFUSALS=("Can't use this folder" "Can&apos;t use this folder" "Can’t use this folder" "To protect your privacy" "choose another folder" "Choose another folder")

picker_package() { # dump -> the package attribute of its first node, or nothing
  grep -o 'package="[^"]*"' "$1" 2>/dev/null | head -1 | sed 's/package="//;s/"$//'
}

picker_refusal_text() { # dump -> prints the refusal sentence it carries, returns 0; returns 1 when there is none
  local d=$1 s
  [ -s "$d" ] || return 1
  for s in "${PICKER_REFUSALS[@]}"; do
    if grep -qF -- "$s" "$d" 2>/dev/null; then printf '%s' "$s"; return 0; fi
  done
  return 1
}

picker_state() { # dump -> REFUSED | ABSENT | LISTING | NOT-READ, and the sentence behind it in PICKER_STATE_WHY
  local d=$1 pkg rows
  PICKER_STATE_WHY=
  if [ ! -s "$d" ]; then PICKER_STATE_WHY="$d is missing or empty"; echo NOT-READ; return 0; fi
  if picker_refusal_text "$d" >/dev/null; then
    PICKER_STATE_WHY="the screen carries the OS refusal '$(picker_refusal_text "$d")'"
    echo REFUSED; return 0
  fi
  pkg=$(picker_package "$d")
  if [ "$pkg" != com.google.android.documentsui ]; then
    PICKER_STATE_WHY="$d is not the picker's window (package=${pkg:-none})"
    echo NOT-READ; return 0
  fi
  # A LISTING IS THE PICKER'S WINDOW WITH SOMETHING IN IT. A documentsui window carrying no node text at all is a screen
  # this reader cannot read - it is not evidence that the folder is absent, and calling it ABSENT is how "I could not
  # read it" becomes "it was not there".
  rows=$(grep -o '<node' "$d" 2>/dev/null | wc -l)
  if [ "${rows:-0}" -lt 2 ]; then
    PICKER_STATE_WHY="$d is the picker's window but carries $rows node(s), so nothing was listed in it"
    echo NOT-READ; return 0
  fi
  PICKER_STATE_WHY="$d is the picker's window with $rows node(s)"
  echo LISTING
}
