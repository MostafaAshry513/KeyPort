#!/usr/bin/env python3
"""Every script that starts the app suppresses the ANR dialog, through the one shared copy.

WHY. On 2026-12-08 the full gate's qa_touch job returned seven red rows on implicit VIEW and every one was false: 24
uiautomator dumps in the artifact carried the system dialog "Pixel Launcher isn't responding", the dialog is topmost, so
every tap landed on it and KeyPort was never asked to open a file. The image has done this for long enough that
fold_rows.sh had learned to suppress the dialog and pty_rows.sh had set the same global, and no other script had, so
seventeen of them could be blinded the same way. Two scripts carried their own copy of the put-and-read-back, which is
the same shape as the pacing bug: one fix, three copies, and the next script starts from whichever copy its author
found.

WHAT IT ENFORCES
  1. a script that starts the app (an `am start` naming MainActivity, or an `am instrument` that launches it) sources
     lib/anr.inc.sh and calls anr_suppress;
  2. no script outside lib/anr.inc.sh sets hide_error_dialogs itself: the put lives in one place, so the next fix to it
     is one edit. A read is allowed, because a script that writes the value into its own ledger has to read it.
  3. the helper exists and defines both anr_suppress and anr_dialog_in, so a green check is not a green over an empty
     file.

WHAT IT DOES NOT DO. It does not judge whether a run's dialog was suppressed: that is the ledger line the helper writes
to <out-dir>/anr.txt, and a check on the tree cannot see a device.

Usage: anr_setup_check.py [--scripts DIR] | --self-test
"""
import argparse
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
HELPER = os.path.join("lib", "anr.inc.sh")

# The second half is the one that got away: ime_overlay_rows.sh never runs `am start`, it starts the app through
# `am instrument`, so it was outside this rule and on 2026-12-08 it failed twice in a row on the launcher's ANR dialog
# (runs 48023401164 and 48025569748, both dumping root=android with the dialog's own labels).
STARTS_APP = re.compile(r"am\s+start[^\n]*MainActivity|am\s+instrument\b")
# BOTH SOURCE FORMS ARE SOURCING. This matched only `. "$(dirname "$0")/lib/anr.inc.sh"`, so the eleven scripts
# that write `. "$HERE/lib/anr.inc.sh"` - every one of them defining HERE from the same dirname two lines above -
# were reported as never sourcing the lib while doing exactly that, and a reader following the message would have
# added a second include to please a regex. A check that cannot see a correct script reports a red nobody can fix.
# THE SOURCE LINE IS NOT THIS FILE'S BUSINESS ANY MORE. One resolver, lib_src_lines.py, knows the dot form and the
# `source` keyword and the four prefixes the tree writes; a private regex here is how this check reported eleven
# correct scripts as never sourcing the library they source.
import lib_src_lines
HELPER_REL = "lib/anr.inc.sh"
CALLS = re.compile(r"^\s*anr_suppress\b", re.M)
SETS_SETTING = re.compile(r"settings\s+put\s+global\s+hide_error_dialogs")


def check(scripts_dir=HERE, out=sys.stdout):
    problems = []
    helper = os.path.join(scripts_dir, HELPER)
    if not os.path.exists(helper):
        print("anr setup: %s does not exist, so nothing suppresses the dialog" % helper, file=out)
        return 1
    with open(helper, encoding="utf-8") as f:
        htext = f.read()
    for fn in ("anr_suppress()", "anr_dialog_in()", "_anr_dialog_pkg()"):
        if fn not in htext:
            problems.append("%s does not define %s" % (HELPER, fn))
    starters = 0
    for name in sorted(os.listdir(scripts_dir)):
        if not name.endswith(".sh"):
            continue
        path = os.path.join(scripts_dir, name)
        try:
            with open(path, encoding="utf-8", errors="ignore") as f:
                text = f.read()
        except OSError:
            continue
        if SETS_SETTING.search(text) and name != os.path.basename(HELPER):
            problems.append("%s sets hide_error_dialogs itself: the put belongs in %s, or the next fix to it is a third "
                            "copy" % (name, HELPER))
        if not STARTS_APP.search(text):
            continue
        starters += 1
        if not lib_src_lines.sources(text, HELPER_REL):
            problems.append("%s starts the app and does not source %s: a launcher ANR dialog can sit on top of every "
                            "row it judges" % (name, HELPER))
        elif not CALLS.search(text):
            problems.append("%s sources %s and never calls anr_suppress: sourcing is not setup" % (name, HELPER))
    for p in problems:
        print("anr setup: " + p, file=out)
    if problems:
        return 1
    print("anr setup: %d scripts launch the app (an `am start` naming MainActivity, or an `am instrument`) and every "
          "one suppresses the dialog through %s" % (starters, HELPER),
          file=out)
    return 0


SELFTEST_HELPER = """anr_suppress() { :; }
anr_dialog_in() { :; }
_anr_dialog_pkg() { :; }
"""


def self_test():
    import tempfile
    cases = [
        ("clean", {HELPER: SELFTEST_HELPER,
                   "a.sh": '. "$(dirname "$0")/lib/anr.inc.sh"\nanr_suppress "$OUT" setup || true\n'
                           'adb shell am start -n $PKG/.MainActivity\n'}, 0),
        # THE FORM ELEVEN SCRIPTS ACTUALLY WRITE. This case is the regression for the regex that only knew the
        # $(dirname "$0") form and so reported those eleven as never sourcing a lib they source on the line after HERE is
        # set from the same dirname.
        ("the $HERE form is sourcing too", {HELPER: SELFTEST_HELPER,
                                            "a.sh": 'HERE=$(cd "$(dirname "$0")" && pwd)\n'
                                                    '. "$HERE/lib/anr.inc.sh"\nanr_suppress "$OUT" setup || true\n'
                                                    'adb shell am start -n $PKG/.MainActivity\n'}, 0),
        ("no source line", {HELPER: SELFTEST_HELPER,
                            "a.sh": 'adb shell am start -n $PKG/.MainActivity\n'}, 1),
        ("sources but never calls", {HELPER: SELFTEST_HELPER,
                                     "a.sh": '. "$(dirname "$0")/lib/anr.inc.sh"\n'
                                             'adb shell am start -n $PKG/.MainActivity\n'}, 1),
        ("sets the setting itself", {HELPER: SELFTEST_HELPER,
                                     "a.sh": '. "$(dirname "$0")/lib/anr.inc.sh"\nanr_suppress "$OUT"\n'
                                             'adb shell settings put global hide_error_dialogs 1\n'
                                             'adb shell am start -n $PKG/.MainActivity\n'}, 1),
        ("no helper", {"a.sh": 'adb shell am start -n $PKG/.MainActivity\n'}, 1),
        ("helper without the functions", {HELPER: "# empty\n",
                                          "a.sh": '. "$(dirname "$0")/lib/anr.inc.sh"\nanr_suppress "$OUT"\n'
                                                  'adb shell am start -n $PKG/.MainActivity\n'}, 1),
        ("a script that never starts the app is not asked", {HELPER: SELFTEST_HELPER, "b.sh": "echo hi\n"}, 0),
        ("instrumentation without the lib", {HELPER: SELFTEST_HELPER,
                                            "a.sh": 'adb shell am instrument -w app.keyport.ide.test/x\n'}, 1),
        ("instrumentation with the lib", {HELPER: SELFTEST_HELPER,
                                          "a.sh": '. "$(dirname "$0")/lib/anr.inc.sh"\n'
                                                  'anr_suppress "$OUT" ime-overlay || true\n'
                                                  'adb shell am instrument -w app.keyport.ide.test/x\n'}, 0),
    ]
    fails = 0
    for name, files, want in cases:
        d = tempfile.mkdtemp(prefix="anr-setup-selftest-")
        os.makedirs(os.path.join(d, "lib"))
        for fn, body in files.items():
            with open(os.path.join(d, fn), "w", encoding="utf-8") as f:
                f.write(body)
        buf = io.StringIO()
        got = check(d, out=buf)
        ok = got == want
        print("%-42s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
        if not ok:
            fails += 1
            print(buf.getvalue())
    if fails:
        print("anr_setup_check self-test: %d of %d case(s) wrong" % (fails, len(cases)))
        return 1
    print("anr_setup_check self-test: %d of %d cases as expected" % (len(cases), len(cases)))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--scripts", default=HERE)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    return check(a.scripts)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
