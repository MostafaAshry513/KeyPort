#!/usr/bin/env python3
"""Write tools/qa/keymap_defaults.txt from Keymap.DEFAULTS, or refuse when the committed copy is stale.

WHY THIS FILE EXISTS. Seven of the 48 single-chord default bindings did not do what the table said - four were
dead and three ran a different command - and nothing noticed because the table is documentation and the
handlers in dispatchKeyEvent are the implementation. The QA lane presses every chord on a device and asserts
each produces its own command id, and it cannot parse Kotlin on a device, so the population it measures has to
be a file in the tree.

ONE PARSER, TWO CONSUMERS. This script is the only thing that reads Keymap.DEFAULTS. It writes the file; the
device row and the source-level check (app/src/test/.../KeymapDispatchTest.kt) both read the file. A second
parser of the same table would drift from this one exactly as the router drifted from the table.

THE CHORD COLUMN IS WHAT THE APP LOGS, NOT WHAT THE TABLE SPELLS. KeyChord.parse normalises aliases
(Settings.kt:284) and KeyChord.toString (Settings.kt:318) rejoins them, so `ctrl+plus` is written and logged
as `ctrl++`. A row grepping the table's spelling would never match a working chord - the same class of error as
matching KEYCODE_S inside KEYCODE_SLASH, which is why every match here is on a whole normalised chord.

THE FOURTH COLUMN SAYS WHOSE CHORD IT IS. `global` means it is answered wherever the focus is - the panel and the
tree routes run it through the command table instead of swallowing it (ChordScope, Settings.kt) - and
`editor-scope` means it needs a caret or a buffer, so a pane without one keeps it. The column is parsed from
Keymap.EDITOR_SCOPED in Settings.kt, the same set the route reads, so the row and the route cannot disagree.

THE THIRD COLUMN SAYS WHO ACTS. `router` means dispatchKeyEvent has a case for the chord; `editor` means the
vendored sora-editor base view handles it and the router must NOT, because a router case there would take the
key away from the editor's own undo/clipboard/indent. The check re-derives this from the source, so the column
cannot rot silently: a chord moved from one column to the other without the code moving reds.

USAGE
  tools/qa/gen_keymap_defaults.py            write tools/qa/keymap_defaults.txt
  tools/qa/gen_keymap_defaults.py --check    regenerate into a temp file and diff; exit 1 when stale
"""
import re
import sys
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SETTINGS = ROOT / "app/src/main/kotlin/app/keyport/ide/Settings.kt"
OUT = ROOT / "tools/qa/keymap_defaults.txt"

# The chords the vendored base editor handles itself, and that the router must therefore leave alone.
# sora-editor/src/main/java/io/github/rosemoe/sora/widget/EditorKeyEventHandler.java:443-480 is the Ctrl switch
# (V paste, C copy, X cut, A selectAll, Z undo, Y redo, D duplicateLine) and :345 is the TAB/Shift+TAB case.
# Ctrl+Y and Ctrl+Shift+Z are NOT here: the router answers both now, before the view sees the key.
EDITOR_CHORDS = {"ctrl+z", "ctrl+x", "ctrl+c", "ctrl+a", "ctrl+v", "tab", "shift+tab"}

# KeyChord.ALIASES, from Settings.kt:284. Kept in step by the check that reads the same source.
ALIASES = {
    "esc": "escape", "return": "enter", "del": "delete", "ins": "insert", "space": "space", " ": "space",
    "pgup": "pageup", "pgdn": "pagedown", "pagedn": "pagedown", "arrowup": "up", "arrowdown": "down",
    "arrowleft": "left", "arrowright": "right", "plus": "+", "minus": "-", "comma": ",", "period": ".",
    "slash": "/", "backslash": "\\",
}


# THE MODIFIERS ARE REORDERED, NOT KEPT AS WRITTEN. KeyChord.toString() (Settings.kt:318) prints them in the order
# ctrl, shift, alt, meta, so "alt+shift+f8" in DEFAULTS renders as "shift+alt+f8" - and chordIs compares the rendered
# text. A generator that preserved the source order wrote a row the route could never match, and the one chord whose
# source order is not ctrl/shift/alt was exactly that: problems.prev. A python mirror reading the same file agreed with
# the bug, which is why the JVM test found it and the mirror did not.
MOD_ORDER = ["ctrl", "shift", "alt", "meta"]
MOD_ALIAS = {
    "ctrl": "ctrl", "control": "ctrl", "shift": "shift", "alt": "alt", "option": "alt",
    "meta": "meta", "cmd": "meta", "win": "meta", "super": "meta",
}


def normalise_chord(raw):
    """'alt+shift+plus' -> 'shift+alt++': aliases resolved, modifiers in the order the app prints them."""
    parts = []
    for chord in raw.split():
        bits = chord.split("+")
        key = bits[-1].lower()
        key = ALIASES.get(key, key)
        mods, unknown = [], []
        for b in bits[:-1]:
            m = MOD_ALIAS.get(b.lower())
            if m is None:
                unknown.append(b.lower())
            elif m not in mods:
                mods.append(m)
        mods.sort(key=MOD_ORDER.index)
        parts.append("+".join(mods + unknown + [key]))
    return " ".join(parts)


def parse_defaults():
    src = SETTINGS.read_text(encoding="utf-8")
    block = re.search(r"val DEFAULTS: List<Binding> = listOf\((.*?)\)\.map", src, re.S)
    if not block:
        sys.exit("gen_keymap_defaults: Keymap.DEFAULTS not found in Settings.kt - the parser is out of date")
    pairs = re.findall(r'"([^"]+)"\s*to\s*"([^"]+)"', block.group(1))
    if not pairs:
        sys.exit("gen_keymap_defaults: Keymap.DEFAULTS parsed to zero bindings - refusing to write an empty table")
    return [(normalise_chord(k), c) for k, c in pairs]


def parse_editor_scoped():
    """The commands that need a caret, straight out of Settings.kt so there is no second copy of the split."""
    src = SETTINGS.read_text(encoding="utf-8")
    block = re.search(r"val EDITOR_SCOPED: Set<String> = setOf\((.*?)\)", src, re.S)
    if not block:
        sys.exit("gen_keymap_defaults: Keymap.EDITOR_SCOPED not found in Settings.kt - the parser is out of date")
    out = set(re.findall(r'"([^"]+)"', block.group(1)))
    if not out:
        sys.exit("gen_keymap_defaults: EDITOR_SCOPED parsed to zero commands - refusing to write a table with no scope")
    return out


def render():
    rows = []
    singles = 0
    multis = 0
    editor_scoped = parse_editor_scoped()
    for chord, cmd in parse_defaults():
        if " " in chord:
            multis += 1
            continue
        singles += 1
        where = "editor" if chord in EDITOR_CHORDS else "router"
        scope = "editor-scope" if cmd in editor_scoped else "global"
        rows.append(f"{chord}\t{cmd}\t{where}\t{scope}")
    if singles == 0:
        sys.exit("gen_keymap_defaults: zero single-chord bindings - refusing to write an empty table")
    head = (f"# Keymap.DEFAULTS: {singles} single-chord bindings ({multis} multi-chord excluded). "
            f"Generated by tools/qa/gen_keymap_defaults.py - do not edit. "
            f"Columns: chord, command id, router|editor, global|editor-scope")
    return head + "\n" + "\n".join(rows) + "\n"


def main():
    text = render()
    if "--check" in sys.argv:
        if not OUT.exists():
            sys.exit(f"gen_keymap_defaults: {OUT.relative_to(ROOT)} is missing - run tools/qa/gen_keymap_defaults.py")
        with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as tmp:
            tmp.write(text)
            tmp_path = tmp.name
        r = subprocess.run(["diff", "-u", str(OUT), tmp_path], capture_output=True, text=True)
        Path(tmp_path).unlink()
        if r.returncode != 0:
            print("gen_keymap_defaults: tools/qa/keymap_defaults.txt is stale - regenerate with tools/qa/gen_keymap_defaults.py")
            print(r.stdout[:4000])
            sys.exit(1)
        print(f"gen_keymap_defaults: keymap_defaults.txt is in step ({len(text.splitlines()) - 1} bindings)")
        return
    OUT.write_text(text, encoding="utf-8")
    print(f"gen_keymap_defaults: wrote {OUT.relative_to(ROOT)} ({len(text.splitlines()) - 1} bindings)")


if __name__ == "__main__":
    main()
