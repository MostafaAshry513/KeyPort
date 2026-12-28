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
# PAYLOAD kind=synthetic assumption="the SAF refusal is the documentsui window carrying no listing and the OS's own two sentences in place of the contents - Can&apos;t use this folder and To protect your privacy, choose another folder - with Download as the folder the user picked"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Download"/><node package="com.google.android.documentsui" text="Can&apos;t use this folder"/><node package="com.google.android.documentsui" text="To protect your privacy, choose another folder"/></hierarchy>' > "$tmp/refused.xml"
# PAYLOAD kind=synthetic assumption="the same refusal on a build whose resources draw a curly apostrophe in the OS sentence, so the matcher has to see Can’t use this folder as the same refusal and not as a different screen"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Download"/><node package="com.google.android.documentsui" text="Can’t use this folder"/></hierarchy>' > "$tmp/refused-curly.xml"
# PAYLOAD kind=synthetic assumption="the picker's root is a listing whose header is Files on plus the device model and whose rows are the storage locations DCIM, Documents and Download, so a header naming a device is not itself a folder"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Files on sdk_gphone64_x86_64"/><node package="com.google.android.documentsui" text="DCIM"/><node package="com.google.android.documentsui" text="Documents"/><node package="com.google.android.documentsui" text="Download"/></hierarchy>' > "$tmp/root.xml"
# PAYLOAD kind=synthetic assumption="a picker window that has drawn its chrome but no contents yet is a single node, Recent, which is neither a listing nor an absent folder"
printf '%s' '<hierarchy><node package="com.google.android.documentsui" text="Recent"/></hierarchy>' > "$tmp/one-node.xml"
: > "$tmp/empty.xml"
# PAYLOAD kind=synthetic assumption="another app's window - com.android.launcher3 carrying Welcome and Search - is what the dump looks like when the picker is not in front at all, so the package name is what tells them apart"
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
