#!/usr/bin/env bash
# saf_picker_state_selftest.sh - the picker's screen is a refusal, a listing, or a screen this reader could not read.
#
# THE THREE SCREENS ARE LITERAL FILES, and the refusal one is the screen that cost twenty minutes on 2026-12-28: the OS
# will not grant Download, Documents or the root of internal storage, and it says so where the folder's contents would
# have been. A reader that called that screen "the folder is not in the listing" sent its author looking for the folder.
#
# SABOTAGE=1 makes every screen a listing, which is the shape this lib replaced, and the refusal and unreadable cases
# must red.
set -u
cd "$(dirname "$0")/../.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

if [ "${SABOTAGE:-0}" = 1 ]; then
  echo "picker state selftest: SABOTAGE=1 - every screen reads as a listing, and the cases below must red"
  stub='picker_state() { PICKER_STATE_WHY=sabotage; echo LISTING; }'
else
  stub='. tools/qa/lib/saf_picker_state.inc.sh'
fi
state() { bash -c "$stub; picker_state \"\$1\"" _ "$1"; }
why()   { bash -c "$stub; picker_state \"\$1\" >/dev/null; printf '%s' \"\$PICKER_STATE_WHY\"" _ "$1"; }

# THE REFUSAL, AS THE IMAGE DRAWS IT: the picker's own window, no listing, and the OS's two lines where the contents go.
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Download"/><node package="com.google.android.documentsui" text="Can&apos;t use this folder"/><node package="com.google.android.documentsui" text="To protect your privacy, choose another folder"/></hierarchy>' > "$tmp/refused.xml"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Download"/><node package="com.google.android.documentsui" text="Can’t use this folder"/></hierarchy>' > "$tmp/refused-curly.xml"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Files on sdk_gphone64_x86_64"/><node package="com.google.android.documentsui" text="DCIM"/><node package="com.google.android.documentsui" text="Documents"/><node package="com.google.android.documentsui" text="Download"/></hierarchy>' > "$tmp/root.xml"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Recent"/></hierarchy>' > "$tmp/one-node.xml"
: > "$tmp/empty.xml"
printf '%s' '<hierarchy><node package="com.android.launcher3" text="Welcome"/><node package="com.android.launcher3" text="Search"/></hierarchy>' > "$tmp/other.xml"

check 'the refusal screen is REFUSED, not an absent folder'   "[ \"\$(state '$tmp/refused.xml')\" = REFUSED ]"
check 'and the cell can name the sentence the OS drew'        "case \"\$(why '$tmp/refused.xml')\" in *'use this folder'*) : ;; *) false ;; esac"
check 'a build that draws the curly apostrophe is REFUSED too' "[ \"\$(state '$tmp/refused-curly.xml')\" = REFUSED ]"
check 'the picker root listing is a LISTING'                   "[ \"\$(state '$tmp/root.xml')\" = LISTING ]"
check 'the picker window with nothing in it is NOT-READ'       "[ \"\$(state '$tmp/one-node.xml')\" = NOT-READ ]"
check 'an empty dump is NOT-READ, not an absent folder'        "[ \"\$(state '$tmp/empty.xml')\" = NOT-READ ]"
check 'a dump that is not there is NOT-READ'                   "[ \"\$(state '$tmp/gone.xml')\" = NOT-READ ]"
check 'another package is NOT-READ and the package is named'   "[ \"\$(state '$tmp/other.xml')\" = NOT-READ ] && case \"\$(why '$tmp/other.xml')\" in *com.android.launcher3*) : ;; *) false ;; esac"

echo "picker state selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
