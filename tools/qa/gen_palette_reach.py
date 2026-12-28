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


CMD_OPEN = re.compile(r'\bCmd\(')
ARG = re.compile(r'^\s*(?:(?P<name>id|keys)\s*=\s*)?"(?P<val>[^"]*)"\s*$')


def _args_at(src, i):
    """The argument list of the Cmd( that opens at i, split at top-level commas, or None when it does not close."""
    depth = 0
    j = i
    while j < len(src):
        c = src[j]
        if c == '(':
            depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0:
                return src[i + 1:j]
        elif c == '"':
            j += 1
            while j < len(src) and src[j] != '"':
                j += 1
        j += 1
    return None


_CONSTS = None


def tree_consts():
    """`const val NAME = "..."` across app/src/main, so a label held in a constant can be read.

    A palette label is sometimes a constant - `Cmd(AllFilesAccess.PALETTE_LABEL, "")` - and the old pattern required a
    literal, so that entry was skipped without a word. Reading the constants is the difference between a table that
    lists every entry and one that lists the entries this reader happened to understand.
    """
    global _CONSTS
    if _CONSTS is not None:
        return _CONSTS
    _CONSTS = {}
    root = ROOT / 'app' / 'src' / 'main'
    if root.is_dir():
        for f in root.rglob('*.kt'):
            try:
                text = f.read_text(encoding='utf-8', errors='replace')
            except OSError:
                continue
            for m in re.finditer(r'const\s+val\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*String\s*)?=\s*"([^"]*)"', text):
                _CONSTS[m.group(1)] = m.group(2)
    return _CONSTS


def palette_entries(src, consts=None):
    """[(label, normalised body)] for every Cmd entry, and a refusal naming any Cmd it could not read.

    THE ARGUMENTS COME IN ANY ORDER, AND A ROW IT CANNOT READ IS A REFUSAL WITH A LINE NUMBER. The pattern used to
    accept a chord, then an id, then keys - in that order. A merged tree wrote `Cmd("Tasks: Run Task...", id =
    "task.run", "")`, which is the same three arguments with the id first, and this generator reported that task.run
    had no palette entry: a reader parsing one form and reporting the other as absent. Worse than the refusal, which
    at least stops, would have been a parse that skipped the row and regenerated the table without it, so every Cmd(
    in the source is counted and any one this reader cannot read stops the generator with its line number.
    """
    consts = tree_consts() if consts is None else consts
    out = []
    unread = []
    for m in CMD_OPEN.finditer(src):
        line = src.count('\n', 0, m.start()) + 1
        # `private class Cmd(val name: String, ...)` IS THE DECLARATION, NOT AN ENTRY. Reading it as one reported the
        # class's own parameter list as an argument this reader could not understand.
        before = src[max(0, m.start() - 12):m.start()]
        if re.search(r'(?:class|fun)\s+$', before):
            continue
        raw = _args_at(src, m.end() - 1)
        if raw is None:
            unread.append((line, 'the argument list does not close'))
            continue
        parts = [x for x in re.split(r',(?=(?:[^"]*"[^"]*")*[^"]*$)', raw)]
        label = None
        const_parts = []
        for part in parts:
            mm = ARG.match(part)
            if not mm and re.match(r'^\s*(?:[A-Za-z_][A-Za-z0-9_]*\.)*[A-Za-z_][A-Za-z0-9_]*\s*$', part) \
                    and label is None and consts:
                # A LABEL HELD IN A CONSTANT. `Cmd(AllFilesAccess.PALETTE_LABEL, "")` is a real entry, and the old
                # pattern skipped it without saying so - the silent omission this refusal exists to prevent.
                key = part.strip().split('.')[-1]
                if key in consts:
                    label = consts[key]
                    continue
            if not mm:
                unread.append((line, 'argument %r is not a string literal or id=/keys=' % part.strip()[:40]))
                label = None
                break
            if mm.group('name') is None and label is None:
                label = mm.group('val')
        if label is None:
            if not any(l == line for l, _ in unread):
                unread.append((line, 'no label argument'))
            continue
        body = body_at(src, src.index('{', m.end()) if '{' in src[m.end():m.end() + 400] else m.end())
        if body is None:
            unread.append((line, 'the body for the palette entry %r does not close' % label))
            continue
        out.append((label, re.sub(r"\s+", "", body)))
    if unread:
        for line, why in unread:
            print('gen_palette_reach: REFUSED - MainActivity.kt:%d: %s. This reader cannot read that Cmd entry, and a '
                  'generator that skips a row it cannot read writes a table without it.' % (line, why), file=sys.stderr)
        sys.exit(1)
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
                # NAME THE MISMATCH, NOT THE SYMPTOM. "no palette entry" was what this printed for a command whose
                # palette entry existed and ran a different call: on fc08b5d8 the entry for remote.replaceInFiles runs
                # startReplace(true) while the command runs searchScope=null;startReplace(true), and the old sentence
                # sent a reader looking for a missing row instead of a changed one. A near miss - one body ending with
                # the other - is reported with both bodies; with no near miss the message stays what it was.
                near = [(lbl, bd) for bd, lbls in by_body.items() for lbl in lbls
                        if bd and (bodies[cid].endswith(bd) or bd.endswith(bodies[cid]))]
                if near:
                    lbl, bd = near[0]
                    unreachable.append('%s - the palette entry %r runs %s, and the command runs %s: they are not the same '
                                       'call, so this entry does not run this command' % (cid, lbl, bd, bodies[cid]))
                else:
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
            # THE GUIDANCE GOES ON THE FINDINGS THAT ARE ABOUT A MISSING ENTRY, NOT ON EVERY LINE. A line that already
            # says what is wrong - a declared id the palette does have an entry for, or an entry whose call differs from
            # the command's - used to be followed by "has no default chord and no palette entry", which contradicts it.
            if ' - ' in u or 'declared unreachable' in u:
                print("gen_palette_reach: REFUSED - %s" % u, file=sys.stderr)
            else:
                print("gen_palette_reach: REFUSED - %s has no default chord and no palette entry. Give it an entry, or "
                      "declare it in tools/qa/palette_reach_unreachable.txt with the reason it cannot have one." % u,
                      file=sys.stderr)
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

    # 3b. THE ARGUMENTS COME IN ANY ORDER. `Cmd("Tasks: Run Task...", id = "task.run", "")` is the same entry as the
    # chord-then-id form, and the pattern that only accepted one order reported task.run as having no palette entry -
    # which is what refused a merged tree on 2026-12-29.
    named = palette_entries('Cmd("Tasks: Run Task...", id = "task.run", "") { showTasks() }')
    cases.append(("an id before the chord is the same entry", named and named[0][0] == "Tasks: Run Task...", named))

    # 3c. A CMD THIS READER CANNOT READ IS A REFUSAL, NOT A SKIP. A generator that drops the row writes a table without
    # it, which is worse than stopping - so the unreadable case has to raise, and the message has to carry the line.
    try:
        palette_entries('Cmd(SomeObject.UNKNOWN_LABEL, "") { f() }', consts={})
        cases.append(("an unreadable Cmd is refused, not skipped", False, "no refusal"))
    except SystemExit:
        cases.append(("an unreadable Cmd is refused, not skipped", True, "refused"))

    # 4. a LABEL two entries share IS a refusal: a row typing it measures whichever the sort put first
    shared = main.replace('Cmd("Edit: Join Again", "") { joinLines(it) }', 'Cmd("Edit: Join Lines", "") { toggleSplit() }')
    rows, u, a, s = derive(shared, settings, {"edit.orphan"})
    cases.append(("a label two entries share is refused", any("used by 2 entries" in x for x in a), a))

    # 5. a declared line for a command that does not exist is refused - a ratchet whose count only ever falls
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
