#!/usr/bin/env bash
# THE ALL-FILES GRANT, IN ONE PLACE.
#
# KeyPort opens a folder through the SAF picker and reads it with MANAGE_EXTERNAL_STORAGE. Without that appop the app
# answers the picker by opening its own "Allow access to manage all files" page instead, and every row after it measures
# that page. Run 48455612919 SP14 failed exactly that way (t.xml, tq.xml and openchk.xml all carried the page, sp14s.xml
# was the Welcome screen, and the app logged "fold.none: No block to fold here"), and run 48453805820's IME arm read
# com.android.settings in front of the editor for the same reason. The page is not a dialog to dismiss - it is the missing
# grant - so a fixture grants it instead of racing the page.
#
# `pm clear` revokes it (fold_rows.sh:154 recorded that when the FOLD12 block was built), so the call belongs right after
# the clear a fixture does before it opens a project: one implementation here, one call per fixture, never inside a row.
# A fixture that tests the ungranted path on purpose (gap_rows.sh) does not call it.
storage_grant() { # put MANAGE_EXTERNAL_STORAGE allow, read it back, and say so on stderr when it did not land
  adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
  local got; got=$(adb shell appops get "$PKG" MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -m1 MANAGE_EXTERNAL_STORAGE)
  case "$got" in
    *allow*) : ;;
    *) echo "storage_grant: appops read back '${got:-nothing}' - the picker will answer with the app's own all-files page" >&2 ;;
  esac
  echo "$got"
}
storage_granted() { adb shell appops get "$PKG" MANAGE_EXTERNAL_STORAGE 2>/dev/null | grep -q 'MANAGE_EXTERNAL_STORAGE: allow'; }
