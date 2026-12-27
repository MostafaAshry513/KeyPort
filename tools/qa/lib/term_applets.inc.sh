#!/usr/bin/env bash
# Verdicts for "the applets a session needs actually RUN on the device", pure, so tools/qa/term_applets_selftest.sh
# can run them with no emulator.
#
# WHY THIS IS SEPARATE FROM THE JVM TEST. AppletInstallTest proves the shipped binary carries the applets and that the
# install is complete; it runs on the build host. It cannot say that the same applets execute on Android, where the
# binary is shipped as libbusybox.so inside the APK, the applet symlinks live in the app's files directory, and the
# PATH the shell gets is the one LocalShell.env builds. A noexec mount, a SELinux denial, or a PATH that does not carry
# the applet directory all leave a complete install whose commands do not run, and every one of those reads as "the
# shell is broken" with no row saying which part.
ta_has() { printf '%s\n' "$1" | grep -qF -- "$2" && echo 1 || echo 0; }

ta_core_ok() { # text -> the mkdir/cp/mv/rm/ls round trip left exactly the file it should
  { [ "$(ta_has "$1" 'APPLET-CORE-OK')" = 1 ] && [ "$(ta_has "$1" 'APPLET-GONE')" = 1 ]; } && echo 1 || echo 0; }

ta_text_ok() { # text -> sort|uniq -c counted the fixture, and awk/sed/cut answered
  { [ "$(ta_has "$1" '2 b')" = 1 ] && [ "$(ta_has "$1" '1 a')" = 1 ] && [ "$(ta_has "$1" 'TEXT-OK')" = 1 ]; } && echo 1 || echo 0; }

ta_hash_ok() { # text digest -> sha256sum answered with the digest of the fixture
  [ -n "$2" ] && [ "$(ta_has "$1" "$2")" = 1 ] && echo 1 || echo 0; }

ta_absent_ok() { # text -> the shape of a PATH that does not carry the applet directory
  { [ "$(ta_has "$1" 'not found')" = 1 ] || [ "$(ta_has "$1" 'Permission denied')" = 1 ]; } && echo 1 || echo 0; }
