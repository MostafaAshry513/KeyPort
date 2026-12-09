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
         "saf_reach", "saf_open", "ck_text", "ck_crumb", "walk_tap", "folder_walk", "folder_why"]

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
    return "\n".join(out) + "\n"


def node(text, x1, y1, x2, y2, desc=False, cls="android.widget.TextView"):
    attr = "content-desc" if desc else "text"
    return ('<node index="0" %s="%s" class="%s" bounds="[%d,%d][%d,%d]" />' % (attr, text, cls, x1, y1, x2, y2))


def screen(*nodes):
    return '<hierarchy rotation="0">' + "".join(nodes) + "</hierarchy>"


SCREENS = {
    "start":   screen(node("Show roots", 20, 100, 100, 160, desc=True), node("Recent", 200, 400, 800, 460)),
    "drawer":  screen(node("sdk_gphone64_x86_64", 100, 380, 900, 440), node("Downloads", 100, 580, 900, 640),
                      node("Recent", 100, 180, 900, 240)),
    "root":    screen(node("Documents", 200, 480, 900, 540), node("Download", 200, 680, 900, 740),
                      node("USE THIS FOLDER", 600, 2180, 1000, 2260)),
    "docs":    screen(node("kpproj", 200, 480, 900, 540), node("USE THIS FOLDER", 600, 2180, 1000, 2260)),
    "kpproj":  screen(node("kpproj", 60, 120, 500, 190), node("p5.py", 200, 480, 900, 540),
                      node("f.py", 200, 580, 900, 640), node("USE THIS FOLDER", 600, 2180, 1000, 2260)),
    "app":     screen(node("Ln 1, Col 1", 100, 120, 500, 190), node("p5.py", 200, 480, 900, 540),
                      node("f.py", 200, 580, 900, 640)),
    "filetop": screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                      node("p5.py", 200, 580, 900, 640), node("small.txt", 200, 680, 900, 740),
                      node("row %SCROLL%", 200, 780, 900, 840)),
    "filebot": screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                      node("p5.py", 200, 580, 900, 640), node("small.txt", 200, 680, 900, 740),
                      node("big12.txt", 200, 1780, 900, 1840)),
    "app12":   screen(node("Ln 1, Col 1", 100, 120, 500, 190), node("big12.txt", 100, 220, 700, 280)),
    "frozen":  screen(node("d.py", 200, 480, 900, 540), node("p5.py", 200, 580, 900, 640)),
    "search":  screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                      node("p5.py", 200, 580, 900, 640)),
    "longlist": screen(node("Search", 980, 100, 1060, 160, desc=True), node("d.py", 200, 480, 900, 540),
                       node("p5.py", 200, 580, 900, 640), node("row %SCROLL%", 200, 680, 900, 740)),
    "sfield":  screen(node("", 60, 100, 1020, 200, desc="Search", cls="android.widget.EditText")),
    "sempty":  screen(node("No results", 200, 480, 900, 540)),
    "shit":    screen(node("big12.txt", 200, 480, 900, 540)),
}


def run_case(tmp, name, body, screens, trans, scroll):
    d = os.path.join(tmp, name)
    os.makedirs(os.path.join(d, "dev"), exist_ok=True)
    os.makedirs(os.path.join(d, "out"), exist_ok=True)
    json.dump(screens, open(os.path.join(d, "screens.json"), "w"))
    json.dump(trans, open(os.path.join(d, "trans.json"), "w"))
    json.dump(scroll, open(os.path.join(d, "scroll.json"), "w"))
    json.dump({"name": "start", "n": 0}, open(os.path.join(d, "screen.json"), "w"))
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

        cases = []

        out, acts = run_case(tmp, "walk_ok", walk_body, SCREENS, WALK_OK, {})
        cases.append(("the walk descends and taps USE THIS FOLDER", [
            ("rc 0", field(out, "RC") == "0"),
            ("no step named", field(out, "STOP") == ""),
            ("USE THIS FOLDER tapped once", acts.count("action=use-this-folder") == 1),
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

        file_scroll = {"start": {"next": "filetop"}, "filetop": {"next": "filebot"}}
        file_trans = [{"screen": "filebot", "text": "big12.txt", "next": "app12", "action": "open-big12"}]
        out, acts = run_case(tmp, "file_below_fold", file_body, SCREENS, file_trans, file_scroll)
        cases.append(("a file below the fold is reached by scrolling and its tap lands", [
            ("rc 0", field(out, "RC") == "0"),
            ("the open landed", "action=open-big12" in acts),
            ("a swipe came first", acts.index("swipe from=start next=filetop") < acts.index("action=open-big12")),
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

        # MUTATION LEG 1: drop the breadcrumb checkpoint. The kpproj case must then tap USE THIS FOLDER on the wrong
        # screen - which is exactly how run 48203995910 got "Can't use this folder".
        mut = fns.replace('&& dump_to "ck_${1}_$i" && $4 "$OUT/ck_${1}_$i.xml"', '&& dump_to "ck_${1}_$i"')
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
