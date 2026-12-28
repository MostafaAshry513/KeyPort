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

picker_title() { # <dump base> -> "Files in Download", "Files on <device>" and friends, or nothing when nothing has rendered
  # A TITLE IS NOT ALWAYS "Files in <folder>". At the device root - which is where a fresh picker starts - the title reads
  # "Files on sdk_gphone64_x86_64", and a reader that only knew the subfolder form returned nothing while that exact
  # string sat in the dump it had just taken. Every caller that quotes picker_title as the reason it refused was therefore
  # quoting an absence that was not there. Both forms are the picker's own title, so both are read.
  grep -o 'text="Files \(in\|on\) [^"]*"' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/text="//;s/"$//'
}

picker_root_rows() { # <dump base> -> 0 when the dump carries the device root's own listing rows
  # THE ROOT IS A LISTING, NOT AN ERROR STATE. These are the rows the device root draws (the storage entry plus the standard
  # media folders); run_f01_f22.sh's own checker uses the same names, and the point here is that a picker sitting at the
  # root has drawn something a row can navigate from.
  grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' \
    | grep -qE '^(Images|Audio|Videos|Internal storage|Alarms|Android|Audiobooks|DCIM|Documents|Download|Movies|Music|Notifications|Pictures|Podcasts|Recordings|Ringtones|sdk_gphone64_x86_64)$'
}

picker_items() { # <dump base> -> how many item size cells the listing carries
  grep -o 'text="[0-9.]* [kMG]*B"' "$OUT/$1.xml" 2>/dev/null | wc -l | tr -d ' '
}

picker_screen() { # <dump base> -> the first twelve text nodes, so a refusal can quote the screen it saw
  # EMPTY NODES ARE NOT SCREEN CONTENT. The join was `/`, so a dump whose first twelve text values were empty printed
  # `////////////` and the cell that was supposed to say what the picker showed said nothing at all.
  grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -v '^$' | head -12 | tr '\n' '|'
}

picker_settled() { # <dump base> -> 0 when the picker is up AND has drawn a list; 1 when it never got there
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    dump "$1" >/dev/null 2>&1
    if grep -q 'container_save' "$OUT/$1.xml" 2>/dev/null; then
      # A SUBFOLDER TITLE IS NOT THE ONLY PROOF THAT A LIST DREW. This used to require one, and on a picker sitting at the
      # device root - the normal start state - it returned empty at poll 1 and at poll 100 while a full tappable listing was
      # in the dump it had just taken. The row then reported that the picker never rendered a listing, and the refusal came
      # BEFORE picker_to_download, which is the one piece of code that knows how to get from the root to the fixture's
      # folder: the harness's own navigation was unreachable exactly in the state that needed it. So the picker being up
      # plus any listing it drew is the settle, in either title form, by the root's own rows, or by item cells.
      [ -n "$(picker_title "$1")" ] && return 0
      picker_root_rows "$1" && return 0
      [ "$(picker_items "$1")" -gt 0 ] 2>/dev/null && return 0
    fi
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


# THE READERS ARE PROVABLE WITHOUT A DEVICE. A predicate that refuses a correct picker cannot be caught by a row that runs
# on one, because the row reports the refusal as a fact about the product - which is what happened for five groups at once.
# These cases drive the readers on synthetic dumps: the device root (title "Files on <device>", the root's own rows), a
# subfolder, and a dump with the picker's package but no listing at all, which must still be refused.
picker_selftest() {
  local bad=0 n=0 tmp oldout
  oldout=${OUT:-}
  tmp=$(mktemp -d); OUT=$tmp
  _c() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  cat > "$tmp/root.xml" <<'XML'
<node text="Files on sdk_gphone64_x86_64" resource-id="android:id/title" />
<node text="Alarms" /><node text="Android" /><node text="DCIM" /><node text="Documents" /><node text="Download" />
<node resource-id="com.google.android.documentsui:id/container_save" />
XML
  cat > "$tmp/sub.xml" <<'XML'
<node text="Files in kpproj" /><node text="sp.py" />
<node resource-id="com.google.android.documentsui:id/container_save" />
XML
  cat > "$tmp/bare.xml" <<'XML'
<node resource-id="com.google.android.documentsui:id/container_save" />
XML
  _c 'the device root title is read'          '[ "$(picker_title root)" = "Files on sdk_gphone64_x86_64" ]'
  _c 'a subfolder title is still read'        '[ "$(picker_title sub)" = "Files in kpproj" ]'
  _c 'the root rows are a listing'            'picker_root_rows root'
  _c 'a subfolder is not the root'            '! picker_root_rows sub'
  _c 'a picker with no listing has no title'  '[ -z "$(picker_title bare)" ]'
  _c 'and it carries no root rows'            '! picker_root_rows bare'
  OUT=$oldout
  rm -rf "$tmp"
  echo "picker selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}
if [ "${PICKER_SELFTEST:-}" = 1 ]; then picker_selftest; exit $?; fi
