#!/usr/bin/env bash
# THE SAF PICKER'S OWN FACTS, IN ONE PLACE, BECAUSE TWO ROWS NOW NEED THEM.
#
# WHY. Two rows open a fixture through the app's Open picker (Ctrl+O): term_run_local_rows.sh to reach the file F5 and the
# Run command act on, term_f5_rows.sh to reach the file F5 runs. Both used to take one dump four seconds after the chord
# and ask a single question - is there a node whose text is the file name - which made "the listing had not arrived yet"
# and "the folder does not contain the file" the same input. Both then wrote a sentence about the editor from a fact about
# the picker.
#
# THE THREE READS ARE THE PICKER'S OWN, NOT A SLEEP LONG ENOUGH TO HOPE WITH:
#   container_save  its confirm id, present only while the picker is open;
#   Files in <folder>  its listing title, present only once a folder has actually rendered;
#   the size cells  what it is showing, so an evidence cell can say how many items were looked at.
#
# A CALLER GETS a predicate, not a verdict. picker_settled polls and returns 1 when the picker never rendered a listing;
# what that means for the row - NO-SIGNAL about the picker, a FAIL about the Open path, or nothing - stays with the row,
# because only the row knows what it was measuring. Exhausting the poll is never retried into a pass.
#
# USAGE
#   . "$(dirname "$0")/lib/picker.inc.sh"
#   picker_settled tl-open || open_failed "the picker never rendered a listing"
#   title=$(picker_title tl-open); n=$(picker_items tl-open)

. "$(dirname "${BASH_SOURCE[0]}")/text_attrs.inc.sh"   # text_attrs_read()/text_attrs_tap(): the node reader this tap needs
# THE FOLDER THE FIXTURES LIVE IN, NAMED ONCE. The fixtures are pushed to /sdcard/Download, and the platform's listing
# title for that folder has read "Files in Download" - singular - in every dump this tree has of it. What the ROOT DRAWER
# calls the same row has never been read: 0058's run produced a dump taken with the drawer closed, so the row label there
# is unmeasured and both spellings are accepted until a dump with the drawer open says which it is. A crumb with the same
# name exists too, but only after you are already inside, which is why a caller taps the row only when picker_in_download
# is false - from outside there is no crumb to hit by mistake. Seven other scripts in this tree tapped `^Downloads$`,
# plural, and swallowed the miss, which is why the wrong label survived as long as it did; they tap `^Download$` now, and
# this lib is where the name lives if the platform renames it again.
PICKER_DOWNLOAD=Download

picker_in_download() { # <dump base> -> 0 when the listing on screen is the Download folder
  [ "$(picker_title "$1")" = "Files in $PICKER_DOWNLOAD" ]
}

picker_title() { # <dump base> -> "Files in Download" and friends, or nothing when no folder has rendered
  grep -o 'text="Files in [^"]*"' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/text="//;s/"$//'
}

picker_items() { # <dump base> -> how many item size cells the listing carries
  grep -o 'text="[0-9.]* [kMG]*B"' "$OUT/$1.xml" 2>/dev/null | wc -l | tr -d ' '
}

picker_screen() { # <dump base> -> the first twelve text nodes, so a refusal can quote the screen it saw
  # EMPTY NODES ARE NOT SCREEN CONTENT. The join was `/`, so a dump whose first twelve text values were empty printed
  # `////////////` and the cell that was supposed to say what the picker showed said nothing at all.
  grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -v '^$' | head -12 | tr '\n' '|'
}

picker_settled() { # <dump base> -> 0 when the picker is up AND a folder listing has rendered; 1 when it never got there
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    dump "$1" >/dev/null 2>&1
    grep -q 'container_save' "$OUT/$1.xml" 2>/dev/null && [ -n "$(picker_title "$1")" ] && return 0
    sleep 1
  done
  return 1
}

# THE ROUTE TO THE FIXTURE'S FOLDER IS THE ROOTS DRAWER, AND IT IS A WAIT, NOT A TAP AND A SLEEP.
#
# Measured on 2115 (out-run-0057/tl-open.xml, the screen TERM-RUN-LOCAL ended on): the listing said `Files in kpproj`, the
# buttons above it (Images, Audio, Videos, Documents) are search chips that filter by file type and do not navigate, the
# breadcrumb's crumbs are clickable="false" TextViews, and no node anywhere was named Download. The one control that
# navigates is the toolbar's 'Show roots' ImageButton. Opening the drawer does not change the listing title - the title
# behind it stays `Files in kpproj` - so a round that gated on the title changing reported "the crumb did not move it"
# while the drawer was still opening.
picker_listing_is_download() { # <dump base> -> 0 when the listing on screen is the fixture's folder
  # The platform's own label for the folder has been seen singular in the listing title and the drawer row is matched both
  # ways below, so the check accepts either: a title this row refuses to recognise is a NO-SIGNAL about a folder that is
  # on screen.
  case "$(picker_title "$1")" in
    "Files in $PICKER_DOWNLOAD"|"Files in ${PICKER_DOWNLOAD}s") return 0 ;;
  esac
  return 1
}

# A CALLER GETS the picker's own verdict: 0 when the listing on screen is the fixture's folder, 1 with the reason on stdout
# when it could not be reached. Nothing here claims the file is missing - that is the caller's question and the caller's
# sentence.
#
# THE TAP MATCHES THE LABEL THE CONTROL PUBLISHES, AND THE ROW NAMES THE STEP THAT FAILED.
#
# 0058 tapped 'Show roots' through _anr_tap_text(), which matches a node's `text` attribute only. The control is an
# ImageButton with text="" and content-desc="Show roots" (f5-open-0058-81d18c09.xml, com.google.android.documentsui), so
# the tap never happened; the call was `|| true`, so the miss was swallowed too, and the row reported "the drawer never
# offered Download" about a drawer nobody had asked to open. text_attrs_tap() reads the text OR the unescaped content-desc
# and returns the node's centre instead of tapping, so the tap is here and a miss is a return the caller can see.
#
# THREE FAILURES, THREE SENTENCES, AND NONE OF THEM DESCRIBES A SCREEN NOBODY READ: the control is not on the screen; the
# control was tapped and the screen did not change, so the open is not proven; or the drawer drew and carries no Download
# row, in which case the sentence quotes what it does carry.
picker_screen_set() { # <dump base> -> the screen's own values, sorted, so two dumps of one screen compare equal
  text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" both 2>/dev/null | sort | tr '\n' '\t'
}

picker_tap_label() { # <dump base> <ERE> -> 0 when a node matched and was tapped; 1 when no node carried the label
  local xy
  xy=$(text_attrs_tap "$OUT/$1.xml" "$2" 2>/dev/null) || return 1
  ${ADB:-adb} shell input tap $xy >/dev/null 2>&1
  return 0
}

picker_to_download() { # <dump base> -> 0 when the listing is the fixture's folder; 1 with the reason on stdout
  local b=$1 j before after
  picker_listing_is_download "$b" && return 0
  before=$(picker_screen_set "$b")
  [ -n "$before" ] || { printf 'the picker screen could not be read before the tap, so the drawer open could not be proven'; return 1; }
  if ! picker_tap_label "$b" '^Show roots$'; then
    printf 'no node on the picker screen carries the label Show roots, so the roots drawer was never asked to open'
    return 1
  fi
  # THE OPEN IS PROVEN BY THE SCREEN MOVING, NOT BY THE TAP RETURNING. Opening the drawer does not change the listing
  # title - it stays 'Files in <folder>' behind the drawer - so the title cannot answer this question, and a wait gated on
  # the title reported "the crumb did not move it" while the drawer was still opening.
  for j in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1; dump "$b" >/dev/null 2>&1
    after=$(picker_screen_set "$b")
    [ -n "$after" ] && [ "$before" = "$after" ] && continue
    if picker_tap_label "$b" "^${PICKER_DOWNLOAD}s?$"; then
      sleep 1; dump "$b" >/dev/null 2>&1
      picker_listing_is_download "$b" && return 0
      printf 'the roots drawer offered %s and tapping it left the listing on %s' \
        "$PICKER_DOWNLOAD" "$(picker_title "$b")"
      return 1
    fi
    printf 'the roots drawer opened and carries no %s row; it reads: %s' \
      "$PICKER_DOWNLOAD" "$(picker_screen_set "$b" | tr '\t' '|')"
    return 1
  done
  printf 'tapped Show roots and the screen did not change in 10s, so the drawer open is not proven'
  return 1
}
