#!/usr/bin/env python3
"""picker_selftest.py - prove the SAF picker code walks with checkpoints and finds a file below the fold.

WHY THIS EXISTS
  Run 48203995910 redded five rows on "Can't use this folder" and seven more on "the picker never opened big12.txt".
  Both were harness facts, not product findings, and neither could be told apart from one:
    * the folder walk was five best-effort taps (`... || true`) with no check that the screen changed, so when one tap
      missed, USE THIS FOLDER landed on the internal-storage root, which Android refuses by design; the row then said
      the app could not open a project.
    * the file list was scrolled by a fixed number of swipes with no check that the list moved, so a file below the fold
      was never reached and the row said the picker never opened it.
  This test drives the SHIPPED functions - they are cut out of run_f01_f22.sh by name, not copied - against a fake adb
  that models a picker screen by screen, and asserts:
    1. the walk descends and taps USE THIS FOLDER when every screen arrives;
    2. a drawer that stays open stops the walk at the named step and never taps USE THIS FOLDER;
    3. a kpproj tap that does not navigate stops the walk at kpproj for the same reason (this is run 48203995910's shape:
       the tap landed, the screen did not change, and the next tap refused the folder);
    4. a file below the fold is reached by scrolling and its tap lands;
    5. a file that is genuinely absent reports NO-SIGNAL naming the search, not a refusal;
    6. a list that does not scroll says so instead of swiping twelve times at nothing.
  Two mutation legs then break the shipped code on purpose and require the matching case to notice: dropping the
  breadcrumb checkpoint must make the kpproj case tap USE THIS FOLDER, and dropping the identical-dump check must make
  the frozen-list case stop saying "did not scroll".

USAGE
  python3 tools/qa/picker_selftest.py        exit 0 when every case behaves, 1 when one does not
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "run_f01_f22.sh")
INC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib", "dump.inc.sh")

FUNCS = ["txt", "key", "ctrl", "tap_text", "tapt", "saf_name_re", "saf_scroll_tap", "saf_search_tap",
         "saf_reach", "chooser_answer", "saf_open", "saf_opened", "saf_open_row", "ck_text", "ck_drawer",
         "ck_crumb", "edge_drawer", "walk_tap", "folder_walk", "folder_why", "folder_use", "folder_search"]

FAKE = r'''#!/usr/bin/env python3
# fake adb for picker_selftest: a screen machine, so a tap only moves the screen when the screen really carries that node.
import html, json, os, re, sys, time

st = os.environ["FAKE_STATE"]
def rd(n, d):
    try:
        return json.load(open(os.path.join(st, n)))
    except Exception:
        return d
def wr(n, v):
    json.dump(v, open(os.path.join(st, n), "w"))
screens = rd("screens.json", {})
trans = rd("trans.json", [])
scroll = rd("scroll.json", {})
cur = rd("screen.json", {"name": "start", "n": 0})
dev = os.path.join(st, "dev", "u.xml")
os.makedirs(os.path.dirname(dev), exist_ok=True)

def log(line):
    with open(os.path.join(st, "actions.log"), "a") as f:
        f.write(line + "\n")

def cur_xml():
    x = screens.get(cur["name"], '<hierarchy rotation="0"></hierarchy>')
    return x.replace("%SCROLL%", str(cur.get("n", 0)))

def node_at(xml, px, py):
    for m in re.finditer(r"<node [^>]*>", xml):
        n = m.group(0)
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        if x1 <= px <= x2 and y1 <= py <= y2:
            t = re.search(r' text="([^"]*)"', n)
            d = re.search(r'content-desc="([^"]*)"', n)
            label = html.unescape(t.group(1)) if t and t.group(1) else (html.unescape(d.group(1)) if d else "")
            if label:
                return label
    return ""

def save():
    wr("screen.json", cur)

argv = sys.argv[1:]
if argv[:1] == ["shell"]:
    a = argv[1:]
    head = a[0] if a else ""
    if head.startswith("input "):
        # txt() sends `input text 'x'` as ONE shell argument, so every text_input transition in these cases was dead code:
        # the fake read the whole string as a subcommand and typed nothing. Split it the way the device shell would.
        a = head.split(None, 2) + a[1:]
        head = "input"
    if head == "rm":
        if os.path.exists(dev):
            os.remove(dev)
        sys.exit(0)
    if head == "date":
        print(int(time.time()))
        sys.exit(0)
    if head == "test":
        sys.exit(0 if os.path.exists(dev) and os.path.getsize(dev) > 0 else 1)
    if head == "stat":
        print(int(os.path.getmtime(dev)) if os.path.exists(dev) else "")
        sys.exit(0)
    if head == "uiautomator":
        # A ZERO-BYTE DUMP IS REPRODUCIBLE HERE. run 48214667094 has 17 of them, all on the first dump after an action, and
        # the picker code read every one as "the name is not on this screen". fail.json n=k makes the next k dumps write
        # nothing while still exiting 0, which is exactly the shape the device produces.
        fj = rd("fail.json", {"n": 0})
        if fj.get("n", 0) > 0:
            fj["n"] = fj["n"] - 1
            wr("fail.json", fj)
            open(dev, "w").close()
            print("ERROR: could not dump")
            sys.exit(0)
        open(dev, "w").write(cur_xml())
        print("UI hierchary dumped to: /sdcard/u.xml")
        sys.exit(0)
    if head == "input":
        what = a[1] if len(a) > 1 else ""
        if what == "tap":
            px, py = int(a[2]), int(a[3])
            label = node_at(cur_xml(), px, py)
            log("tap screen=%s at=%d,%d text=%r" % (cur["name"], px, py, label))
            for t in trans:
                if t.get("screen") == cur["name"] and t.get("text") == label:
                    if t.get("next"):
                        cur["name"] = t["next"]
                        save()
                    log("action=%s screen=%s text=%r next=%s" % (t.get("action", ""), cur["name"], label, t.get("next")))
                    break
            sys.exit(0)
        if what == "swipe":
            frm = cur["name"]
            s = scroll.get(frm, {})
            if s.get("counter"):
                cur["n"] = cur.get("n", 0) + 1
                save()
                log("swipe from=%s counter=%d" % (frm, cur["n"]))
            elif s.get("next"):
                cur["name"] = s["next"]
                save()
                log("swipe from=%s next=%s" % (frm, s["next"]))
            else:
                log("swipe from=%s no-change" % frm)
            sys.exit(0)
        if what == "text":
            v = (a[2] if len(a) > 2 else "").strip("'")
            log("text screen=%s value=%r" % (cur["name"], v))
            for t in trans:
                if t.get("screen") == cur["name"] and t.get("text_input") == v:
                    if t.get("next"):
                        cur["name"] = t["next"]
                        save()
                    break
            sys.exit(0)
        if what in ("keyevent", "keycombination"):
            if what == "keyevent" and (a[2] if len(a) > 2 else "") == "66":
                log("enter screen=%s" % cur["name"])
            sys.exit(0)
    if head == "am":
        if len(a) > 1 and a[1] == "force-stop":
            cur = {"name": "start", "n": 0}
            save()
            log("force-stop -> start")
        sys.exit(0)
    if head == "getprop":
        print("0")          # not an emulator: the DocumentsUI data reset stays out of these cases
        sys.exit(0)
    if head == "pidof":
        print("1234")
        sys.exit(0)
    sys.exit(0)
if argv[:1] == ["exec-out"]:
    if len(argv) > 1 and argv[1] == "cat":
        if os.path.exists(dev):
            sys.stdout.write(open(dev).read())
        sys.exit(0)
    if len(argv) > 1 and argv[1] == "screencap":
        sys.stdout.buffer.write(b"\x89PNG\r\n\x1a\n")
        sys.exit(0)
sys.exit(0)
# PAYLOAD kind=synthetic assumption="the fake adb is a program that answers 'screencap' with a PNG header and exits 0 for every other call, because the picker code under test needs only those two answers; no device capture is involved and none is claimed"
'''


def extract_functions(path, names):
    """Cut the named functions out of the shipped script by brace counting, so the test runs the real text."""
    src = open(path).read()
    out = []
    for name in names:
        m = re.search(r"^%s\(\)\s*\{" % re.escape(name), src, re.M)
        if not m:
            raise SystemExit("picker_selftest: %s() is not in %s" % (name, path))
        depth, i = 0, m.start()
        while i < len(src):
            if src[i] == "{":
                depth += 1
            elif src[i] == "}":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        out.append(src[m.start():i + 1])
    k = re.search(r"^declare -A K=\(.*?\)$", src, re.M | re.S)
    if k:
        out.append(k.group(0))
    else:
        # A LEG THAT SOURCES THE SHARED MAP NO LONGER CARRIES IT, and this harness read the map out of the leg's own text:
        # once run_f01_f22.sh began sourcing lib/keycodes.inc.sh the regex found nothing, the extracted functions ran with
        # an EMPTY map, ${K[down]} expanded to nothing, the walk sent no key, and the case died on a missing act. The map is
        # read from the library when the file does not carry one, and keycode_of with it, because the extracted functions
        # call it too. The map itself is unchanged - up 19, down 20, left 21, right 22, enter 66, home 122, end 123.
        lib = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'lib', 'keycodes.inc.sh')
        lsrc = open(lib, encoding='utf-8').read()
        lk = re.search(r"^declare -A K=\(.*?\)$", lsrc, re.M | re.S)
        if not lk:
            raise SystemExit('picker_selftest: neither %s nor lib/keycodes.inc.sh carries a declare -A K, so the extracted '
                             'functions would run with an empty map and send no key at all' % path)
        out.append(lk.group(0))
        if 'keycode_of' in src:
            ko = re.search(r"^keycode_of\(\)\s*\{.*?^\}", lsrc, re.M | re.S)
            if ko:
                out.append(ko.group(0))
    return "\n".join(out) + "\n"


# EVERY NODE CARRIES THE PACKAGE IT CAME FROM, because the walk now reads it. A real dump has one on every node, and the
# read-back after the folder grant asks which window is on screen: the app's own (package="app.keyport.ide") means the
# picker returned, and anything else means a system dialog still holds the screen. A fixture without packages could not
# tell those apart, which is how the old read-back came to assert a prompt the harness itself suppresses.
PICKER_PKG = "com.google.android.documentsui"
APP_PKG = "app.keyport.ide"


def node(text, x1, y1, x2, y2, desc=False, cls="android.widget.TextView"):
    attr = "content-desc" if desc else "text"
    return ('<node index="0" %s="%s" class="%s" package="%%PKG%%" bounds="[%d,%d][%d,%d]" />' % (attr, text, cls, x1, y1, x2, y2))


def screen(*nodes, pkg=PICKER_PKG):
    return '<hierarchy rotation="0">' + "".join(n.replace("%PKG%", pkg) for n in nodes) + "</hierarchy>"


SCREENS = {
    "start":   screen(node("Show roots", 20, 100, 100, 160, desc=True), node("Recent", 200, 400, 800, 460)),
    "drawer":  screen(node("sdk_gphone64_x86_64", 100, 380, 900, 440), node("Downloads", 100, 580, 900, 640),
                      node("Recent", 100, 180, 900, 240)),
    "root":    screen(node("Files on sdk_gphone64_x86_64", 100, 300, 900, 360), node("Documents", 200, 480, 900, 540),
                      node("Download", 200, 680, 900, 740), node("USE THIS FOLDER", 600, 2180, 1000, 2260)),
    "docs":    screen(node("kpproj", 200, 480, 900, 540), node("USE THIS FOLDER", 600, 2180, 1000, 2260)),
    "kpproj":  screen(node("kpproj", 60, 120, 500, 190), node("p5.py", 200, 480, 900, 540),
                      node("f.py", 200, 580, 900, 640), node("USE THIS FOLDER", 600, 2180, 1000, 2260)),
    "app":     screen(node("Ln 1, Col 1", 100, 120, 500, 190), node("p5.py", 200, 480, 900, 540),
                      node("f.py", 200, 580, 900, 640), pkg=APP_PKG),
    "filetop": screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                      node("p5.py", 200, 580, 900, 640), node("small.txt", 200, 680, 900, 740),
                      node("row %SCROLL%", 200, 780, 900, 840)),
    "filebot": screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                      node("p5.py", 200, 580, 900, 640), node("small.txt", 200, 680, 900, 740),
                      node("big12.txt", 200, 1780, 900, 1840)),
    "app12":   screen(node("Ln 1, Col 1", 100, 120, 500, 190), node("big12.txt", 100, 220, 700, 280), pkg=APP_PKG),
    "frozen":  screen(node("d.py", 200, 480, 900, 540), node("p5.py", 200, 580, 900, 640)),
    "search":  screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                      node("p5.py", 200, 580, 900, 640)),
    "longlist": screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                       node("p5.py", 200, 580, 900, 640), node("row %SCROLL%", 200, 680, 900, 740)),
    "sfield":  screen(node("", 60, 100, 1020, 200, desc="Search", cls="android.widget.EditText")),
    "sempty":  screen(node("No results", 200, 480, 900, 540)),
    "shit":    screen(node("big12.txt", 200, 480, 900, 540)),
    # the tree picker with a search in its toolbar, for the drawer-free path: the drawer here is the SYSTEM picker's, so
    # a drawer that will not open must not decide whether the tree is measured at all
    "startsearch": screen(node("Show roots", 20, 100, 100, 160, desc=True),
                          node("Search", 980, 100, 1060, 160, desc=True), node("Recent", 200, 400, 800, 460)),
    "sres":    screen(node("kpproj", 200, 480, 900, 540), node("Recent", 100, 180, 900, 240)),
    # THE PICKER AS RUN 48237489497 ACTUALLY OPENED IT, taken from that run's fo_0_0.xml: the device root, its folder
    # list, the privacy notice over it, and no drawer button and no search field anywhere in the dump.
    "pickerroot": screen(node("New folder", 640, 100, 760, 160, desc=True),
                         node("sdk_gphone64_x86_64", 20, 120, 400, 190),
                         node("Files on sdk_gphone64_x86_64", 40, 350, 700, 410),
                         node("Can\u2019t use this folder", 190, 560, 800, 610),
                         node("To protect your privacy, choose another folder", 190, 620, 900, 660),
                         node("Alarms", 160, 870, 400, 920),
                         node("Documents", 160, 1170, 400, 1220),
                         node("Download", 650, 1170, 900, 1220),
                         node("anr-setup.xml", 170, 2360, 500, 2410),
                         node("USE THIS FOLDER", 20, 2190, 300, 2230)),
    # "up" comes FIRST in document order, which is what let one alternation tap it instead of the drawer button
    "startback": screen(node("Navigate up", 20, 100, 100, 160, desc=True), node("Show roots", 900, 100, 1000, 160, desc=True),
                        node("Recent", 200, 400, 800, 460)),
    "back":    screen(node("Recent", 200, 400, 800, 460)),
    # the system resolver, exactly as it appeared over big12.txt: package="android" and the app is one of three handlers
    "chooser": '<hierarchy rotation="0"><node index="0" text="" class="android.widget.FrameLayout" package="android" '
               'bounds="[0,0][1080,2340]">'
               + node("Open with", 200, 300, 800, 360) + node("Chrome", 200, 480, 900, 540)
               + node("HTML Viewer", 200, 580, 900, 640) + node("KeyPort", 200, 680, 900, 740)
               + node("Just once", 200, 1800, 700, 1860) + node("Always", 720, 1800, 1000, 1860)
               + "</node></hierarchy>",
}


def came_first(acts, first, second):
    """Whether `first` was logged before `second`, and False when either is absent.

    .index() ON A LIST THAT MAY NOT CONTAIN THE STRING RAISES, so a case built on it fails as a traceback rather than as a
    named assertion - the one shape a reader cannot act on. This returns False when either act is missing, and the case's
    own name then says which one the walk did not produce.
    """
    if first not in acts or second not in acts:
        return False
    return acts.index(first) < acts.index(second)


def run_case(tmp, name, body, screens, trans, scroll, fails=0):
    d = os.path.join(tmp, name)
    os.makedirs(os.path.join(d, "dev"), exist_ok=True)
    os.makedirs(os.path.join(d, "out"), exist_ok=True)
    json.dump(screens, open(os.path.join(d, "screens.json"), "w"))
    json.dump(trans, open(os.path.join(d, "trans.json"), "w"))
    json.dump(scroll, open(os.path.join(d, "scroll.json"), "w"))
    json.dump({"name": "start", "n": 0}, open(os.path.join(d, "screen.json"), "w"))
    json.dump({"n": fails}, open(os.path.join(d, "fail.json"), "w"))
    open(os.path.join(d, "actions.log"), "w").close()
    env = dict(os.environ)
    env.update({"FAKE_STATE": d, "OUT": os.path.join(d, "out"), "DUMP_ADB": os.path.join(tmp, "adb"),
                "PATH": os.path.join(tmp, "bin") + ":" + env.get("PATH", ""),
                "DUMP_SETTLE": "0", "DUMP_ATTEMPTS": "2", "PKG": "app.keyport.ide", "CTRL": "113"})
    script = "\n".join([
        "set -u",
        ". %s" % json.dumps(INC),
        ". %s" % json.dumps(os.path.join(tmp, "fns.sh")),
        "sleep() { :; }",
        "fresh() { adb shell am force-stop com.google.android.documentsui; }",
        body,
    ])
    p = subprocess.run(["bash", "-c", script], env=env, capture_output=True, text=True, timeout=300)
    actions = open(os.path.join(d, "actions.log")).read()
    return p.stdout + p.stderr, actions


def field(out, key):
    m = re.search(r"^%s=(.*)$" % re.escape(key), out, re.M)
    return m.group(1) if m else ""


WALK_OK = [
    {"screen": "start", "text": "Show roots", "next": "drawer"},
    {"screen": "drawer", "text": "sdk_gphone64_x86_64", "next": "root"},
    {"screen": "root", "text": "Documents", "next": "docs"},
    {"screen": "docs", "text": "kpproj", "next": "kpproj"},
    {"screen": "kpproj", "text": "USE THIS FOLDER", "next": "app", "action": "use-this-folder"},
]
WALK_OK_SCROLL = {"start": {"next": "drawer"}, "drawer": {"next": "root"}, "root": {"next": "docs"},
                  "docs": {"next": "kpproj"}, "kpproj": {"next": "app"}}


def main():
    tmp = tempfile.mkdtemp()
    try:
        adb = os.path.join(tmp, "adb")
        open(adb, "w").write(FAKE)
        os.chmod(adb, 0o755)
        # the shipped functions call bare `adb`; the dump helper takes DUMP_ADB. One fake serves both, on PATH.
        os.makedirs(os.path.join(tmp, "bin"), exist_ok=True)
        shutil.copy(adb, os.path.join(tmp, "bin", "adb"))
        os.chmod(os.path.join(tmp, "bin", "adb"), 0o755)
        fns = extract_functions(SRC, FUNCS)
        open(os.path.join(tmp, "fns.sh"), "w").write(fns)

        # the walk needs a "Show roots" tap to open the drawer; the fake moves the screen on the tap itself, so the
        # scroll map only has to cover the swipes the file code makes.
        walk_body = 'folder_walk; echo "RC=$?"; echo "STOP=${FOLDER_STOP:-}"; FOLDER_OK=0; REF=0; PROJ=0; echo "WHY=$(folder_why)"'
        file_body = 'saf_open big12.txt 0; echo "RC=$?"; echo "REASON=${SAF_REASON:-}"; echo "WHY=${SAF_REVEAL_WHY:-}"'
        row_body = ('res() { echo "ROW=$1|$3|SAFREASON=${SAF_REASON:-empty}"; }; resn() { echo "ROW=$1|NS|$4"; }; '
                    'saf_open big12.txt 0; echo "RC=$?"; echo "FAILFLAG=${SAF_OPEN_FAIL:-}"; '
                    'echo "REASON=${SAF_REASON:-}"; saf_open_row')

        cases = []

        out, acts = run_case(tmp, "walk_ok", walk_body, SCREENS, WALK_OK, {})
        cases.append(("the walk descends and taps USE THIS FOLDER", [
            ("rc 0", field(out, "RC") == "0"),
            ("no step named", field(out, "STOP") == ""),
            ("USE THIS FOLDER tapped once", acts.count("action=use-this-folder") == 1),
        ], out, acts))

        # A POST-TAP SCREEN THAT IS STILL THE PICKER IS A STOP, and this is the case the read-back exists for: when the
        # ALLOW tap has not dismissed the system dialog, the walk has not finished driving it, and the rows must say so
        # rather than read the picker's own rows as an app tree. Before the read-back asked for the window, this screen
        # was indistinguishable from a correct grant.
        still = [dict(t) for t in WALK_OK]
        for t in still:
            if t.get("action") == "use-this-folder":
                t["next"] = "kpproj"
        out, acts = run_case(tmp, "still_picker", walk_body, SCREENS, still, {})
        # THE WALK'S RETURN IS NOT THE ASSERTION: folder_use taps best-effort and returns 0, and the stop it names is the
        # finding the rows read. What this case proves is that a picker still on screen is named as one, with the window
        # it read in the reason, instead of being read as a granted folder.
        cases.append(("a grant that leaves the picker on screen names the system dialog", [
            ("the step is named", field(out, "STOP") == "the system dialog after the grant"),
            ("the reason names the window it read", PICKER_PKG in field(out, "WHY")),
            ("the reason is not a guess about the taps", "the folder was not granted" not in field(out, "WHY")),
        ], out, acts))

        stuck = [dict(t) for t in WALK_OK]
        for t in stuck:
            if t["text"] == "sdk_gphone64_x86_64":
                t["next"] = None
        out, acts = run_case(tmp, "drawer_stuck", walk_body, SCREENS, stuck, {})
        cases.append(("a drawer that stays open stops the walk at the device entry", [
            ("rc 1", field(out, "RC") == "1"),
            ("the step is named", field(out, "STOP") == "the device entry"),
            ("USE THIS FOLDER never tapped", "action=use-this-folder" not in acts),
            ("the row's reason names the step", "stopped at the device entry" in field(out, "WHY")),
        ], out, acts))

        # run 48203995910's shape: the kpproj tap lands, the screen does not change, and the next tap refuses the folder
        stuck2 = [dict(t) for t in WALK_OK]
        for t in stuck2:
            if t["text"] == "kpproj" and t["screen"] == "docs":
                t["next"] = None
        out, acts = run_case(tmp, "kpproj_stuck", walk_body, SCREENS, stuck2, {})
        cases.append(("a kpproj tap that does not navigate stops the walk before USE THIS FOLDER", [
            ("rc 1", field(out, "RC") == "1"),
            ("the step is named", field(out, "STOP") == "kpproj"),
            ("USE THIS FOLDER never tapped", "action=use-this-folder" not in acts),
        ], out, acts))

        # THE PICKER AS IT REALLY OPENED: no drawer button, no search field, the folder list on screen. Run 48237489497
        # lost the whole folder walk here and reported "no node matching 'Show roots|Open drawer'", then a search it could
        # not open. The walk must take the shortest path when the list is already up.
        root_trans = [{"screen": "start", "text": "Documents", "next": "docs"},
                      {"screen": "docs", "text": "kpproj", "next": "kpproj"},
                      {"screen": "kpproj", "text": "USE THIS FOLDER", "next": "app", "action": "use-this-folder"}]
        rscr = dict(SCREENS); rscr["start"] = SCREENS["pickerroot"]
        out, acts = run_case(tmp, "picker_at_root", walk_body, rscr, root_trans, {})
        cases.append(("a picker that opens on its folder list is walked without the drawer or the search", [
            ("rc 0", field(out, "RC") == "0"),
            ("no step named", field(out, "STOP") == ""),
            ("USE THIS FOLDER tapped once", acts.count("action=use-this-folder") == 1),
            ("no swipe was needed", "swipe" not in acts),
            ("the drawer was never asked for", "Show roots" not in acts),
        ], out, acts))

        # THE DRAWER IS THE SYSTEM PICKER'S, NOT KEYPORT'S. A picker whose drawer will not open still has a search, and
        # the folder walk reaches kpproj through it - the fallback the file rows have had all along. Run 48225957126 lost
        # the whole tree to a drawer: five rows reported NO-SIGNAL about it, so this case is the control for that.
        ssearch = [{"screen": "start", "text": "Show roots", "next": None},
                   {"screen": "start", "text": "Search", "next": "sfield"},
                   {"screen": "sfield", "text_input": "kpproj", "next": "sres"},
                   {"screen": "sres", "text": "kpproj", "next": "kpproj"},
                   {"screen": "kpproj", "text": "USE THIS FOLDER", "next": "app", "action": "use-this-folder"}]
        sscr = dict(SCREENS); sscr["start"] = SCREENS["startsearch"]
        out, acts = run_case(tmp, "drawer_dead_search", walk_body, sscr, ssearch, {})
        cases.append(("a drawer that will not open is walked around through the picker's search", [
            ("rc 0", field(out, "RC") == "0"),
            ("no step named", field(out, "STOP") == ""),
            ("USE THIS FOLDER tapped once", acts.count("action=use-this-folder") == 1),
            ("the drawer was tried first", "tap screen=start at=60,130 text='Show roots'" in acts),
            ("the search was the way in", "tap screen=sres" in acts),
        ], out, acts))

        sempty_tr = [{"screen": "start", "text": "Show roots", "next": None},
                     {"screen": "start", "text": "Search", "next": "sfield"},
                     {"screen": "sfield", "text_input": "kpproj", "next": "sempty"}]
        out, acts = run_case(tmp, "drawer_dead_search_empty", walk_body, sscr, sempty_tr, {})
        cases.append(("a search that finds no folder names both attempts instead of only the last", [
            ("rc 1", field(out, "RC") == "1"),
            ("USE THIS FOLDER never tapped", "action=use-this-folder" not in acts),
            ("the drawer attempt is kept", "attempt 1" in field(out, "WHY")),
            ("the search attempt is kept", "search:" in field(out, "WHY")),
            ("the stop names the drawer step", field(out, "STOP") == "the roots drawer"),
        ], out, acts))

        file_scroll = {"start": {"next": "filetop"}, "filetop": {"next": "filebot"}}
        file_trans = [{"screen": "filebot", "text": "big12.txt", "next": "app12", "action": "open-big12"}]
        out, acts = run_case(tmp, "file_below_fold", file_body, SCREENS, file_trans, file_scroll)
        _miss = [a for a in ("swipe from=start next=filetop", "action=open-big12") if a not in acts]
        cases.append(("a file below the fold is reached by scrolling and its tap lands"
                      + ("" if not _miss else " (the walk did not produce: %s)" % ", ".join(_miss)), [
            ("rc 0", field(out, "RC") == "0"),
            ("the open landed", "action=open-big12" in acts),
            ("a swipe came first", came_first(acts, "swipe from=start next=filetop", "action=open-big12")),
        ], out, acts))

        long_scroll = {"start": {"next": "longlist"}, "longlist": {"counter": True}}
        absent_trans = [{"screen": "longlist", "text": "Search", "next": "sfield"},
                        {"screen": "sfield", "text_input": "big12.txt", "next": "sempty"}]
        out, acts = run_case(tmp, "file_absent", file_body, SCREENS, absent_trans, long_scroll)
        cases.append(("a file that is genuinely absent reports the search, not a refusal", [
            ("rc 1", field(out, "RC") == "1"),
            ("the reason names the picker", "the picker never opened big12.txt" in field(out, "REASON")),
            ("the search is named", "found nothing" in field(out, "WHY")),
            ("the scroll is named too", "without the name appearing" in field(out, "WHY")),
            ("no refusal is claimed", "refused" not in field(out, "REASON")),
        ], out, acts))

        out, acts = run_case(tmp, "list_frozen", file_body, SCREENS, [], {})
        cases.append(("a list that does not scroll says so instead of swiping at nothing", [
            ("rc 1", field(out, "RC") == "1"),
            ("the frozen list is named", "did not scroll" in field(out, "WHY")),
            ("no refusal is claimed", "refused" not in field(out, "REASON")),
        ], out, acts))

        # THE DRAWER BUTTON IS ITS OWN PATTERN. "Navigate up" sits first in document order on this screen, so a single
        # alternation would tap it and the walk would then report a drawer tap that never landed.
        ere = dict(SCREENS)
        ere["start"] = SCREENS["startback"]
        trans_back = [{"screen": "start", "text": "Show roots", "next": "drawer"},
                      {"screen": "start", "text": "Navigate up", "next": "back"}]
        out, acts = run_case(tmp, "drawer_ere", walk_body, ere, trans_back + WALK_OK, {})
        cases.append(("the drawer tap cannot be won by Navigate up", [
            ("rc 0", field(out, "RC") == "0"),
            ("the drawer button was the one tapped", "text='Show roots'" in acts),
            ("up was never tapped", "text='Navigate up'" not in acts),
        ], out, acts))

        # A PICKER WHOSE DRAWER BUTTON IS NOT IN THE DUMP still opens: the third try is a left-edge swipe.
        edge_screens = dict(SCREENS)
        edge_screens["start"] = SCREENS["back"]
        out, acts = run_case(tmp, "drawer_edge", walk_body, edge_screens, WALK_OK, {"start": {"next": "drawer"}})
        cases.append(("a drawer with no button on screen opens from the left-edge swipe", [
            ("rc 0", field(out, "RC") == "0"),
            ("the swipe came first", "swipe from=start next=drawer" in acts),
            ("USE THIS FOLDER tapped", acts.count("action=use-this-folder") == 1),
        ], out, acts))

        # THE CONTROL THE RUN NEEDED: the tap lands, the system chooser comes up, and the script answers it.
        chooser_trans = [{"screen": "filebot", "text": "big12.txt", "next": "chooser"},
                         {"screen": "chooser", "text": "KeyPort", "next": "app12", "action": "choose-keyport"}]
        out, acts = run_case(tmp, "chooser_answered", file_body, SCREENS, chooser_trans, file_scroll)
        cases.append(("a system Open-with chooser is answered and the file opens", [
            ("rc 0", field(out, "RC") == "0"),
            ("KeyPort was chosen", "action=choose-keyport" in acts),
            ("the row is not told the picker never opened it", "never opened" not in field(out, "REASON")),
        ], out, acts))

        # AND THE OTHER DIRECTION: the chooser stays up, so the run must red naming the chooser, never report NO-SIGNAL.
        stuck_chooser = [{"screen": "filebot", "text": "big12.txt", "next": "chooser"}]
        out, acts = run_case(tmp, "chooser_stuck", row_body, SCREENS, stuck_chooser, file_scroll)
        cases.append(("a chooser left up reds and names the chooser, and is never NO-SIGNAL", [
            ("rc 1", field(out, "RC") == "1"),
            ("the tap was recorded as made", field(out, "FAILFLAG") == "1"),
            ("the reason names the chooser", "Open-with chooser" in field(out, "REASON")),
            ("the row is a FAIL", "ROW=R01-SAF-OPEN|0|" in out),
            ("no leftover picker reason was carried into the row", "SAFREASON=empty" in out),
        ], out, acts))

        # A ZERO-BYTE DUMP IS A FAILED DUMP. One is recovered by the helper's own retry; a persistent one is named, and it
        # is never turned into "the name is not on this screen".
        out, acts = run_case(tmp, "zero_byte_recovered", file_body, SCREENS, file_trans, file_scroll, fails=1)
        cases.append(("a single zero-byte dump is retried and the open still lands", [
            ("rc 0", field(out, "RC") == "0"),
            ("the open landed", "action=open-big12" in acts),
        ], out, acts))

        out, acts = run_case(tmp, "zero_byte_persists", file_body, SCREENS, file_trans, file_scroll, fails=99)
        cases.append(("a zero-byte dump that persists is named, not read as an absent file", [
            ("rc 1", field(out, "RC") == "1"),
            ("the unread screen is named", "could not be read" in field(out, "REASON")),
            ("the absent name is not claimed", "never on screen to tap" not in field(out, "REASON")),
        ], out, acts))

        # MUTATION LEG 1: drop the breadcrumb checkpoint. The kpproj case must then tap USE THIS FOLDER on the wrong
        # screen - which is exactly how run 48203995910 got "Can't use this folder".
        mut = fns.replace('elif $4 "$OUT/ck_${1}_$i.xml"; then return 0', 'elif true; then return 0')
        if mut == fns:
            raise SystemExit("picker_selftest: the checkpoint call moved; mutation leg 1 has nothing to break")
        open(os.path.join(tmp, "fns.sh"), "w").write(mut)
        out, acts = run_case(tmp, "mut_no_crumb", walk_body, SCREENS, stuck2, {})
        cases.append(("MUTATION: without the breadcrumb checkpoint the kpproj case taps USE THIS FOLDER", [
            ("the mutant walks on", field(out, "RC") == "0"),
            ("USE THIS FOLDER tapped on the Documents screen", "tap screen=docs" in acts and "text='USE THIS FOLDER'" in acts),
        ], out, acts))

        # MUTATION LEG 2: drop the identical-dump check. The frozen-list case must stop naming the frozen list.
        open(os.path.join(tmp, "fns.sh"), "w").write(fns)
        mut2 = fns.replace('''    if [ "$cur" = "$prev" ]; then
      SAF_REVEAL_WHY="the picker's list did not scroll (swipe $i left the screen byte-identical, so the surface under the swipe was not the list)"
      return 1
    fi''', '')
        if mut2 == fns:
            raise SystemExit("picker_selftest: the identical-dump check moved; mutation leg 2 has nothing to break")
        open(os.path.join(tmp, "fns.sh"), "w").write(mut2)
        out, acts = run_case(tmp, "mut_frozen", file_body, SCREENS, [], {})
        cases.append(("MUTATION: without the identical-dump check the frozen list is no longer named", [
            ("the mutant no longer says it did not scroll", "did not scroll" not in field(out, "WHY")),
        ], out, acts))

        # MUTATION LEG 3: put "Navigate up" back into the drawer alternation. The drawer case must then tap it.
        mut3 = fns.replace("walk_tap fo_0 'Show roots|Open drawer' 'the roots drawer' ck_drawer",
                           "walk_tap fo_0 'Show roots|Open drawer|Navigate up' 'the roots drawer' ck_drawer")
        if mut3 == fns:
            raise SystemExit("picker_selftest: the drawer tap moved; mutation leg 3 has nothing to break")
        open(os.path.join(tmp, "fns.sh"), "w").write(mut3)
        out, acts = run_case(tmp, "mut_drawer_ere", walk_body, ere, trans_back + WALK_OK, {})
        cases.append(("MUTATION: with Navigate up in the alternation the drawer case taps up", [
            ("up was tapped", "text='Navigate up'" in acts),
        ], out, acts))

        bad = 0
        for name, checks, out, acts in cases:
            ok = all(c for _, c in checks)
            print(("PASS " if ok else "FAIL ") + name)
            if not ok:
                bad += 1
                for label, c in checks:
                    print("     %-4s %s" % ("ok" if c else "no", label))
                print("     stdout: " + out.strip().replace("\n", " | ")[:600])
                print("     actions: " + acts.strip().replace("\n", " | ")[:600])
        print("picker_selftest: %d case(s), %d failed" % (len(cases), bad))
        return 0 if bad == 0 else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
