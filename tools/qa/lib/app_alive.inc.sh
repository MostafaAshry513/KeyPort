# app_alive.inc.sh - is the app's process still there, and is a dropped adb call a death.
#
# WHY THIS IS AN INCLUDE. Four drivers each carried their own copy of alive() and the copies disagreed: three
# asked `adb shell pidof` once and read any failure as the app being dead, and r07_rows.sh retried once with a
# comment saying why - "one failed pidof is not a death certificate: adb can drop a call under load, and the row
# must not read that as a crash". Two of the four also called bare `adb` while r05_copy_rows.sh called $ADB, and
# this tree has lib/adb_argv.inc.sh because ADB is a command AND its arguments and must never be a quoted word.
#
# THE RETRY IS THE ONE THAT SURVIVES, because a dropped adb call reading as an app death is a FALSE FAIL, and a
# false fail in a gate is worse than a false pass: it is a red that does not mean anything, which is the shape
# every defect found on 2026-12-29 had. Three drivers now assert what r07 asserted.
#
# TWO SECONDS IS A GUESS AND SAYS SO. Nothing in this tree has measured how long adb takes to recover a dropped
# call; the number is r07's, kept because it is the only one anybody wrote down. What would replace it: a row
# that drops a call on purpose and measures the recovery, which does not exist yet.
#
# NEEDS: $PKG (the package under test), and $ADB if the caller carries one - it falls back to `adb` rather than
# expanding an unset variable into an empty command.

alive() { local a="${ADB:-adb}"; $a shell pidof "$PKG" >/dev/null || { sleep 2; $a shell pidof "$PKG" >/dev/null; }; }
