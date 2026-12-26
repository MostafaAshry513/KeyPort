#!/usr/bin/env bash
# THE ONE WAY TO GET A DOCUMENT INTO THE EDITOR FROM adb, and the precondition that says whether the editor is there at all.
#
# WHY THIS FILE EXISTS. On 2026-12-20 two lanes spent a night's dispatches on the same wall without knowing it was the same
# wall. The reopen rows came back NO-SIGNAL four times: "the app never reached the editor in 91s over 27 dump(s)". The
# fixer's fast-tap rows failed three runs in a row: first the Ctrl+P "open file by name" palette, which indexes the OPEN
# PROJECT and therefore answers nothing on a fresh install with no folder open, then a SAF content URI refused on screen
# with a SecurityException. Every one of those runs measured a screen the app was never on.
#
# TWO FACTS, BOTH LEARNED THE HARD WAY, AND BOTH ENCODED BELOW:
#   1. A SAF content URI is readable because the SENDER granted the read, not because the caller holds the all-files
#      appop. `am start` without --grant-read-uri-permission opens the app and it refuses the document on screen.
#      The all-files grant is still worth having (some paths are reached directly), but it is not the mechanism.
#   2. The Ctrl+P palette is not an open idiom for a fresh install. It lists the project's files; with no folder open it
#      has nothing to list. A row that relies on it is measuring the welcome tab and calling it a product failure.
#
# WHAT A CALLER GETS. doc_open_file opens a fixture that is ALREADY under /sdcard/Download - it does not push one, and
# this header said it did until 2026-12-26, which is why term_band_rows opened a file nobody had planted and abstained
# seven rows on it. The caller plants the fixture; this file grants the appop, starts the document with the read grant
# and an explicit component, and waits for the tab to appear in a certified dump. It returns 0 with the
# dump's text on stdout, or 1 with DOC_OPEN_WHY set - never a silent success, because "the file is open" is the premise
# every row in these files rests on and a premise that fails quietly turns into a product verdict.
#
# editor_on_screen is the precondition row's predicate: the status bar's own 'Ln n, Col m' or a tab strip entry. It is
# deliberately not "the package is running" - the app can be up, on the welcome tab, and be nowhere near an editor.
#
# USAGE
#   . "$(dirname "$0")/lib/doc_open.inc.sh"
#   doc_open_file kp_reopen.txt text/plain && echo "opened"
#   editor_on_screen "$(screen some-dump)" && echo "the editor is there"

PKG=${PKG:-app.keyport.ide}
DOC_OPEN_WHY=""

# The content URI the external-storage provider serves for a file under Download. The provider is the one the app's own
# picker hands back, so a URI built here is the same shape the app is written against.
doc_uri() { # name-under-Download -> content URI
  printf 'content://com.android.externalstorage.documents/document/primary%%3ADownload%%2F%s' "$1"
}

# Open a fixture that the caller has already put under /sdcard/Download. Returns 0 when a certified dump shows the tab,
# 1 with DOC_OPEN_WHY otherwise - and the two reasons it can give are "not on the device" (the caller's planting) and
# "never appeared in a dump" (the app's side), which are different facts about different things.
# Write the current reason where a caller that captured stdout can still find it.
doc_open_note() { printf '%s' "${DOC_OPEN_WHY:-}" > "$(doc_open_reason_file)" 2>/dev/null || true; }

doc_open_file() { # name-under-Download [mime] [wait-seconds]
  local name=$1 mime=${2:-text/plain} wait=${3:-20} uri i
  uri="$(doc_uri "$name")"
  DOC_OPEN_WHY=""
  : > "$(doc_open_reason_file)" 2>/dev/null || true
  adb shell mkdir -p /sdcard/Download >/dev/null 2>&1
  if ! adb shell "test -f /sdcard/Download/$name" >/dev/null 2>&1; then
    DOC_OPEN_WHY="the fixture /sdcard/Download/$name is not on the device, so there is nothing to open"
    doc_open_note
    return 1
  fi
  adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
  adb shell am start -a android.intent.action.VIEW -d "'$uri'" -t "$mime" \
    --grant-read-uri-permission --grant-write-uri-permission -n "$PKG/.MainActivity" >/dev/null 2>&1
  for i in $(seq 1 "$wait"); do
    sleep 1
    adb shell uiautomator dump /sdcard/docopen.xml >/dev/null 2>&1
    if adb exec-out cat /sdcard/docopen.xml 2>/dev/null | grep -q "$name"; then
      adb exec-out cat /sdcard/docopen.xml 2>/dev/null
      return 0
    fi
  done
  DOC_OPEN_WHY="the document $name never appeared in a dump ${wait}s after the VIEW intent (uri $uri); a SecurityException here means the read grant did not arrive"
  doc_open_note
  return 1
}

# Is the editor on screen? The status bar prints its own caret as 'Ln n, Col m'; a tab strip carries a file name.
# Anything else - the welcome tab, a picker, a dialog - is not the editor, and a row written there measures nothing.
editor_on_screen() { # the screen's text, one node per line
  printf '%s\n' "$1" | grep -qE 'Ln [0-9]+, Col [0-9]+|untitled\.txt|[A-Za-z0-9_.-]+\.(py|kt|js|sh|txt|md|java|c|rs|go|sql)'
}

# THE REASON HAS TO SURVIVE A CALLER THAT CAPTURES STDOUT. doc_open_file prints the dump's text, so a caller that wants
# that text MUST write `OPEN=$(doc_open_file ...)` - and a command substitution runs in a subshell, so DOC_OPEN_WHY set
# inside it is thrown away. term_run_local_rows.sh:55 does exactly that, and this reader then printed its default for
# every failure: the row reported "the app never reached the editor" on every build, a confident cause it had never read.
# Found by dev E on TERM-RUN-LOCAL, 21 Dec.
#
# So the reason travels in a FILE as well as a variable. The file is the one that survives a subshell, the variable is
# the one that costs nothing when it does, and this reader prefers the variable and falls back to the file. A reason that
# only ever lives in a variable is a reason a caller can lose without knowing.
doc_open_reason_file() { printf '%s/doc-open.why' "${OUT:-/tmp}"; }

# The sentence a precondition row writes when the editor is not there. One shape, so a reader can grep it.
doc_open_why() {
  if [ -n "${DOC_OPEN_WHY:-}" ]; then
    printf '%s' "$DOC_OPEN_WHY"
  elif [ -s "$(doc_open_reason_file)" ]; then
    cat "$(doc_open_reason_file)"
  else
    printf '%s' 'the app never reached the editor, and this reader found no reason recorded'
  fi
}
