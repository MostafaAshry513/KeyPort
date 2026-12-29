#!/usr/bin/env python3
"""Write tools/qa/palette_reach.txt: for every command with no default chord, the palette entry that runs it.

WHY THIS FILE EXISTS. A command with no default chord has no key, so the palette is the only way a user reaches it -
and nothing said which palette entry that is. "It is in the palette" was an assumption: the palette builds its rows
from the same Cmd list the label comes from, but the entry's lambda and the command's lambda are two pieces of text
that nothing compared, and an entry rewired to another command would leave the id it used to run with no route at all.

ONE TABLE, TWO CONSUMERS, the same shape as keymap_defaults.txt. The device row (palette_reach_rows.sh) presses each
label and reads the app's own `keymap cmd-run=<label>` line, and cannot parse Kotlin on a device, so the population it
measures has to be a file in the tree. This script is the only thing that reads the two lists.

HOW A LABEL IS MATCHED TO A COMMAND. By the body, not by a first call: `"file.closeOthers" to { closeTabs(true) }` and
`Cmd("File: Close Other Tabs", "Ctrl+Alt+W") { closeTabs(true) }` are the same text once whitespace is gone, and a
first-call match would have paired `closeTabs(true)` with `closeTabs(false)` - the two commands that differ only in
their argument. An id whose body matches no entry is REFUSED by name, and a label two entries share is refused too: a
row that types a label the palette resolves to two rows measures whichever one the sort put first.

Usage:
  tools/qa/gen_palette_reach.py            write tools/qa/palette_reach.txt
  tools/qa/gen_palette_reach.py --check    regenerate into a temp file and diff; exit 1 when stale
  tools/qa/gen_palette_reach.py --selftest  prove each refusal reds, on fixtures built in a temp directory
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAIN = ROOT / "app/src/main/kotlin/app/keyport/ide/MainActivity.kt"
SETTINGS = ROOT / "app/src/main/kotlin/app/keyport/ide/Settings.kt"
OUT = ROOT / "tools/qa/palette_reach.txt"
DECLARED = ROOT / "tools/qa/palette_reach_unreachable.txt"


def body_at(text, at):
    """The brace-matched body of the block that starts at or after [at]."""
    op = text.find("{", at)
    if op < 0:
        return None
    depth = 0
    for i in range(op, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[op + 1:i]
    return None


def command_bodies(src):
    """{id: normalised lambda body} from the one place the app maps ids to lambdas."""
    start = src.find("private val cmdIds")
    end = src.find("private fun reloadKeymap")
    if start < 0 or end <= start:
        sys.exit("gen_palette_reach: the cmdIds block is not where this parser looks for it - it is out of date")
    block = src[start:end]
    out = {}
    for m in re.finditer(r'"([a-z]+\.[A-Za-z]+)"\s*to\s*\{', block):
        b = body_at(block, m.end() - 1)
        if b is None:
            sys.exit("gen_palette_reach: the lambda for %s does not close - refusing to guess" % m.group(1))
        out[m.group(1)] = re.sub(r"\s+", "", b)
    if not out:
        sys.exit("gen_palette_reach: cmdIds parsed to zero commands - refusing to write an empty table")
    return out


def palette_entries(src):
    """[(label, normalised body)] for every Cmd entry.

    THE ARGUMENTS ARE SKIPPED, NOT PATTERN-MATCHED. A row carries a chord, an id, both or neither, and the merge that
    introduced `Cmd("File: Save", id = "file.save", "")` also wrote `Cmd("Tasks: Run Task...", id = "task.run", "")` -
    the id BEFORE the chord. A regex that lists the arguments in one order stops matching the other, and then every row
    in that order silently vanishes: that is exactly how `task.run` and `task.edit` were reported as having no palette
    entry while both rows were in the file. So the label is read, the argument list is walked to its own closing paren
    (string-aware, because a chord can contain a quote), and only the `{` after it matters. The body is still what a
    command is matched by; this function only has to find the bodies.
    """
    out = []
    for m in re.finditer(r'Cmd\("', src):
        i = m.end()
        j = i
        while j < len(src) and src[j] != '"':
            j += 2 if src[j] == "\\" else 1
        label = src[i:j]
        k = j + 1
        depth = 1
        while k < len(src) and depth > 0:
            ch = src[k]
            if ch == '"':
                k += 1
                while k < len(src) and src[k] != '"':
                    k += 2 if src[k] == "\\" else 1
            elif ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            k += 1
        while k < len(src) and src[k] in " \t":
            k += 1
        if k >= len(src) or src[k] != "{":
            continue
        b = body_at(src, k)
        if b is None:
            sys.exit("gen_palette_reach: the body for the palette entry %r does not close" % label)
        out.append((label, re.sub(r"\s+", "", b)))
    if not out:
        sys.exit("gen_palette_reach: the Cmd list parsed to zero entries - refusing to write an empty table")
    return out


def default_chords(src_settings):
    """The command ids that already carry a default chord, read from Keymap.DEFAULTS the way the keymap generator does."""
    block = re.search(r"val DEFAULTS: List<Binding> = listOf\((.*?)\)\.map", src_settings, re.S)
    if not block:
        sys.exit("gen_palette_reach: Keymap.DEFAULTS not found in Settings.kt - the parser is out of date")
    return {c for _, c in re.findall(r'"([^"]+)"\s*to\s+"([^"]+)"', block.group(1))}


def declared():
    """The commands allowed to have no palette entry, each with the reason on its line."""
    out = {}
    if DECLARED.exists():
        for line in DECLARED.read_text(encoding="utf-8").splitlines():
            if line.lstrip().startswith("#") or not line.strip():
                continue
            head = line.split("#", 1)[0].strip()
            if head:
                out[head] = line.split("#", 1)[1].strip() if "#" in line else ""
    return out


def derive(main_text, settings_text, declared_ids):
    bodies = command_bodies(main_text)
    entries = palette_entries(main_text)
    chords = default_chords(settings_text)

    by_body, labels = {}, {}
    for label, b in entries:
        by_body.setdefault(b, []).append(label)
        labels.setdefault(label, []).append(b)

    rows, unreachable, ambiguous = [], [], []
    for cid in sorted(bodies):
        if cid in chords:
            continue
        found = by_body.get(bodies[cid], [])
        if not found:
            if cid not in declared_ids:
                unreachable.append(cid)
            continue
        if cid in declared_ids:
            unreachable.append(cid + " (declared unreachable but the palette does have an entry for it - delete its line)")
            continue
        # TWO ENTRIES FOR ONE COMMAND IS NOT AN AMBIGUITY, IT IS TWO ROWS. terminal.new is offered both as "Terminal: New
        # Terminal" and as "Terminal: Local shell (new tab)", and a row can type either: what must not be ambiguous is a
        # LABEL, because that is what the row types.
        for label in found:
            if "\t" in label:
                ambiguous.append("the palette label %r carries a tab, so it cannot be a column" % label)
            if len(labels.get(label, [])) > 1:
                ambiguous.append("the palette label %r is used by %d entries, so typing it measures whichever the sort puts first" % (label, len(labels[label])))
            rows.append((cid, label))
    stale = [d for d in sorted(declared_ids) if d not in bodies]
    return rows, unreachable, ambiguous, stale


def render(main_text, settings_text):
    rows, unreachable, ambiguous, stale = derive(main_text, settings_text, declared())
    if unreachable or ambiguous or stale:
        for u in unreachable:
            print("gen_palette_reach: REFUSED - %s has no default chord and no palette entry. Give it an entry, or declare it "
                  "in tools/qa/palette_reach_unreachable.txt with the reason it cannot have one." % u, file=sys.stderr)
        for a in ambiguous:
            print("gen_palette_reach: REFUSED - " + a, file=sys.stderr)
        for s in stale:
            print("gen_palette_reach: REFUSED - %s is declared unreachable and is not a command id any more - delete its line" % s,
                  file=sys.stderr)
        sys.exit(1)
    head = ("# Commands with no default chord, and the palette entry that runs each. "
            "Generated by tools/qa/gen_palette_reach.py - do not edit. Columns: command id, palette label")
    return head + "\n" + "\n".join("%s\t%s" % r for r in rows) + "\n"


def selftest():
    """One case per rule, on a synthetic source: a fixture built from today's tree breaks when today's tree changes."""
    main = """
    private val commands: List<Cmd> by lazy { listOf(
        Cmd("Edit: Join Lines", "") { joinLines(it) },
        Cmd("Edit: Join Again", "") { joinLines(it) },
        Cmd("View: Split", "Ctrl+\\\\") { toggleSplit() },
    ) }
    private val cmdIds: Map<String, () -> Unit> by lazy { mapOf(
        "edit.joinLines" to { joinLines(it) },
        "view.split" to { toggleSplit() },
        "edit.orphan" to { orphan() },
    ) }
    private fun reloadKeymap() {}
    """
    settings = """val DEFAULTS: List<Binding> = listOf(
        "ctrl+j" to "view.split"
    ).map { (k, c) -> Binding(KeySeq.parse(k)!!, c) }
    """
    cases = []

    # 1. a command with no chord and no entry is refused BY NAME - the case the table exists to make impossible
    rows, u, a, s = derive(main, settings, set())
    cases.append(("a command with no chord and no entry is named", any("edit.orphan" in x for x in u), u))

    # 2. the same command, declared with its reason, is accepted
    rows, u, a, s = derive(main, settings, {"edit.orphan"})
    cases.append(("a declared command is accepted", not u and not a and not s, u + a + s))

    # 3. TWO ENTRIES FOR ONE COMMAND IS TWO ROWS, NOT A REFUSAL - terminal.new is offered twice on the real tree
    rows, u, a, s = derive(main, settings, {"edit.orphan"})
    cases.append(("two entries for one command produce two rows",
                  sum(1 for r in rows if r[0] == "edit.joinLines") == 2 and not a, rows))

    # 4. a LABEL two entries share IS a refusal: a row typing it measures whichever the sort put first
    shared = main.replace('Cmd("Edit: Join Again", "") { joinLines(it) }', 'Cmd("Edit: Join Lines", "") { toggleSplit() }')
    rows, u, a, s = derive(shared, settings, {"edit.orphan"})
    cases.append(("a label two entries share is refused", any("used by 2 entries" in x for x in a), a))

    # 5. THE ARGUMENT ORDER DOES NOT MATTER: `id` before the chord is the form the merge wrote, and a parser that lists
    # the arguments in one order reports every row in the other order as having no entry at all.
    reordered = main.replace('Cmd("Edit: Join Again", "") { joinLines(it) }',
                             'Cmd("Edit: Join Again", id = "edit.joinAgain", "") { joinLines(it) }')
    rows, u, a, s = derive(reordered, settings, {"edit.orphan"})
    cases.append(("a row with the id before the chord is still found",
                  sum(1 for r in rows if r[0] == "edit.joinLines") == 2 and not a, rows))

    # 6. a declared line for a command that does not exist is refused - a ratchet whose count only ever falls
    rows, u, a, s = derive(main, settings, {"edit.orphan", "edit.gone"})
    cases.append(("a stale declaration is refused", any("edit.gone" in x for x in s), s))

    bad = 0
    for name, ok, detail in cases:
        print("  %s %s" % ("ok  " if ok else "FAIL", name))
        if not ok:
            print("        %r" % (detail,))
        bad += 0 if ok else 1
    print("gen_palette_reach self-test: %d passed, %d failed" % (len(cases) - bad, bad))
    return 1 if bad else 0


def main():
    if "--selftest" in sys.argv:
        return selftest()
    text = render(MAIN.read_text(encoding="utf-8"), SETTINGS.read_text(encoding="utf-8"))
    if "--check" in sys.argv:
        if not OUT.exists():
            sys.exit("gen_palette_reach: %s is missing - run tools/qa/gen_palette_reach.py" % OUT.relative_to(ROOT))
        with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as tmp:
            tmp.write(text)
            path = tmp.name
        r = subprocess.run(["diff", "-u", str(OUT), path], capture_output=True, text=True)
        Path(path).unlink()
        if r.returncode != 0:
            print("gen_palette_reach: tools/qa/palette_reach.txt is stale - regenerate with tools/qa/gen_palette_reach.py")
            print(r.stdout[:4000])
            return 1
        print("gen_palette_reach: palette_reach.txt is in step (%d entries)" % (len(text.splitlines()) - 1))
        return 0
    OUT.write_text(text, encoding="utf-8")
    print("gen_palette_reach: wrote %s (%d entries)" % (OUT.relative_to(ROOT), len(text.splitlines()) - 1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
