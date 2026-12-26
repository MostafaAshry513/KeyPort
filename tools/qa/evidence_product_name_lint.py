#!/usr/bin/env python3
"""Reject an evidence cell that names a file the PRODUCT owns, because the emitter will refuse the row it belongs to.

WHY THIS EXISTS
  On 2026-12-19 PTY12-SETTINGS measured its Ctrl+, chord correctly and was written NO-SIGNAL anyway.
  lib/row_cells.inc.sh's row_evidence_missing treats every *.json/*.txt/*.png/*.xml/*.md/*.raw token in an evidence
  cell as a file THIS RUN WROTE and requires it to exist and be non-empty, and the cell carried "settings.json" - the
  app's own file, named as if it were an artifact. res() looked for fo-out/settings.json, found nothing, and refused a
  PASS the row could stand on.

  THAT IS ONLY TRUE WHERE THE SHARED EMITTER RUNS. A script that defines its own res() replaces it - run_f01_f22.sh,
  diff_frames.sh and r11a_hunk_rows.sh all do - and their private emitters never call row_evidence_missing, so the same
  cell in one of those is a trap for the day the row moves to the shared emitter and not a defect today. The first cut
  of this check judged every res/resm site and called four such cells defects; two of them were measured PASS in real
  runs, which is how the mistake surfaced. The emitter is resolved here the way bash resolves it - the script's own
  definition first, then its includes - and a site whose emitter does not check is counted as latent.

  The rule that separates the two kinds of name is not "does it look like a file" - both do - but "does the product's
  own source name it". settings.json is a string literal in the app; a2.txt is not. That is what this reads.

WHAT IT DOES NOT FLAG
  A fixture the row itself writes into the output directory (r11a_hunk_rows.sh cites two.txt, viewer_fit.sh cites
  big12.txt, and both write those names into $OUT): those are cited because the run wrote them, which is exactly what
  the emitter asks for. And the CLAIM is never judged: naming the product's file there is how a row says what it
  measured, and the claim is not evidence-checked.

  IT FAILS CLOSED ON A TREE IT CANNOT READ. No app/ sources means no population, which is not a clean tree - that is a
  NO-SIGNAL and its own exit code, the same way evidence_cell_lint refuses a scan that judged nothing.

USAGE
  evidence_product_name_lint.py [--root .] [--list] [--self-test]
"""
import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import emitter_args_check as eac  # noqa: E402  (the one argument splitter these checks share)

EMITTERS = ("res", "resn", "resm", "resnc", "resq")
# ONLY THE EMITTERS THAT RUN row_evidence_missing ARE A RED. res and resm call it (lib/row_cells.inc.sh:165, :222);
# resn does not, so a resn cell naming a product file is refused by nothing today. It is still a trap - convert that row
# to res and it breaks on its next run - so the count travels in the summary as a latent list that does not fail.
CHECKED = ("res", "resm")
# THE SAME EXTENSIONS THE EMITTER TREATS AS CITATIONS. A token with another extension is not a citation at all, so
# flagging it here would be a finding the emitter never acts on.
ARTIFACT = re.compile(r"^[A-Za-z0-9_.-]+\.(?:json|txt|png|xml|md|raw)$")
LITERAL = re.compile(r'"([A-Za-z0-9_.-]+\.(?:json|txt|png|xml|md|raw))"')


def product_names(root):
    """{filename} for every artifact-shaped name the product's own sources carry as a string literal."""
    out = set()
    app = os.path.join(root, "app")
    for dirpath, _dirs, files in os.walk(app):
        for f in files:
            if not f.endswith((".kt", ".java", ".xml")):
                continue
            try:
                src = open(os.path.join(dirpath, f), errors="replace").read()
            except OSError:
                continue
            out.update(m.group(1) for m in LITERAL.finditer(src))
    return out


def strip_substitutions(text):
    """The cell's own words, without the command substitutions inside it.

    THE CHECK RUNS ON THE EXPANDED CELL AT RUN TIME, so a token inside $(...) is not part of the cell's text: the row
    that writes "the settings tab open: $(has 'settings.json' kb && echo yes || echo no)" publishes "... open: yes", and
    the emitter reads that. Reading the source without this would red a row for the way it computes its evidence - the
    same mistake the emitter's own glob rule was written to avoid. Nested substitutions are removed from the inside out.
    """
    prev = None
    while prev != text:
        prev = text
        text = re.sub(r"\$\([^()]*\)", " ", text)
    return text


def tokens(evidence):
    """The citation-shaped tokens in one evidence cell, as the emitter would read them."""
    out = []
    for raw in re.split(r"[\s;]+", evidence or ""):
        tok = raw.strip(".,;:()'\"")
        if tok and ARTIFACT.match(tok):
            out.append(tok)
    return out


def writes(src, tok):
    """True when the script puts this name in the output directory itself, which is what makes citing it legitimate."""
    return ("$OUT/" + tok) in src or ("${OUT}/" + tok) in src


def emitter_checks(path, src, name, cache):
    """True when the emitter that actually runs at this site calls row_evidence_missing.

    THE SCRIPT'S OWN DEFINITION WINS, THEN ITS INCLUDES - the shell resolves a function the same way, and a private
    res() replaces the shared one wholesale. None when no definition can be found, which is not a green: the site is
    then counted as unjudged rather than passed.
    """
    body = eac._body(src, name)
    if body is None:
        for inc in eac.sourced_files(path, src):
            text = eac.load(inc, cache)
            if text:
                body = eac._body(text, name)
                if body is not None:
                    break
    if body is None:
        return None
    return "row_evidence_missing" in body


def judge(src, names, path=None, cache=None):
    """(findings, latent) - cells that cite a product filename the row never wrote, split by whether the emitter checks.

    findings are (line, row_id, token) from res/resm: those refuse the row on its next run. latent are the same shape
    from the emitters that do not run the evidence check, kept apart so the check does not red a tree for a cell that
    is harmless until somebody changes the row.
    """
    found, latent = [], []
    for line, name, _argc, row_id, args in eac.call_sites(src):
        if name not in EMITTERS:
            continue
        checks = emitter_checks(path, src, name, cache if cache is not None else {}) if path else (name in CHECKED)
        # THE QUOTES ARE NOT STRIPPED HERE: tokens() strips them off every token it reads, so a strip in this function
        # would be a comparison nothing can observe - and the helper walk said exactly that, twice, by breaking both
        # halves of it and finding the subject green either way. One place decides what a token is.
        for tok in tokens(strip_substitutions(args[-1] or "")):
            if tok in names and not writes(src, tok):
                (found if checks else latent).append((line, row_id, tok))
    return found, latent


def scan(root, names):
    """(findings, judged) - and the second number is not decoration: a scan that judged nothing prints like a clean
    tree, so the count travels with the result."""
    qa = os.path.join(root, "tools", "qa")
    cache = {}
    inc = eac.includers(qa, cache)
    found = []
    latent = []
    judged = 0
    for path in eac.scripts(qa):
        try:
            src = open(path, errors="replace").read()
        except OSError:
            continue
        for line, name, argc, row_id, args in eac.call_sites(src):
            if name not in EMITTERS:
                continue
            res = eac.arity_resolved(path, src, name, inc, cache)
            if res is None:
                continue            # the emitter is supplied at run time, so this site has no arity to judge it by
            declared, lowest = res
            if argc > declared or argc < lowest:
                continue            # a short or over-long call is emitter_args_check's subject, not this one
            judged += 1
        f, lat = judge(src, names, path, cache)
        for line, row_id, tok in f:
            found.append((os.path.relpath(path, qa), line, row_id, tok))
        for line, row_id, tok in lat:
            latent.append((os.path.relpath(path, qa), line, row_id, tok))
    return found, latent, judged


def self_test():
    cases = []
    names = {"settings.json", "keybindings.json", "two.txt"}
    # 1. a product filename in the evidence cell, never written by the row: the defect this exists for
    cases.append(("a product filename in the evidence cell is a red",
                  judge('res X "claim" 1 "frame a1.png; settings.json tab: yes"', names),
                  ([(1, "X", "settings.json")], [])))
    # 2. the same name written into the output directory by the row itself: legitimate, and must stay green
    cases.append(("a fixture the row writes into the output directory stands",
                  judge('res X "claim" 1 "frame a1.png; two.txt listing"\nprintf x > "$OUT/two.txt"', names), ([], [])))
    # 3. a name the product never mentions: an ordinary artifact
    cases.append(("an artifact name the product never mentions is not a finding",
                  judge('res X "claim" 1 "frame a1.png a2.txt"', names), ([], [])))
    # 4. the product name in the CLAIM only: that is how a row says what it measured, and the claim is not judged
    cases.append(("a product filename in the claim is not evidence",
                  judge('res X "opens settings.json" 1 "frame a1.png"', names), ([], [])))
    # 5. a second product name, so the rule is not one hard-coded string
    cases.append(("a second product filename is caught the same way",
                  judge('resm X "claim" 1 "no keybindings.json in the dump (a3.txt)"', names),
                  ([(1, "X", "keybindings.json")], [])))
    # 6. a product name inside a command substitution is not part of the cell: the run publishes what the command prints
    cases.append(("a product name inside $(...) is not the cell's own text",
                  judge("res X \"claim\" 1 \"the settings tab open: $(has 'settings.json' kb && echo yes)\"",
                        names), ([], [])))
    # 7. the same cell where the script replaces res() with its own emitter, which does not check evidence: latent
    cases.append(("a private res() that runs no evidence check makes the same cell latent",
                  judge('res() { echo "$1 $3"; }\nres X "claim" 1 "settings.json tab: yes"', names, "/nonexistent/x.sh"),
                  ([], [(2, "X", "settings.json")])))
    # 8. the same cell on a resn: no evidence check runs there, so it is latent and must not fail the tree
    cases.append(("the same cell on a resn is latent, not a red",
                  judge('resn X "claim" "no keybindings.json in the dump (a3.txt)"', names),
                  ([], [(1, "X", "keybindings.json")])))
    bad = 0
    for name, got, want in cases:
        ok = got == want
        print("  %s %s" % ("ok  " if ok else "FAIL", name))
        if not ok:
            print("       got  %r\n       want %r" % (got, want))
            bad += 1
    print("evidence product names self-test: %d passed, %d failed" % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    names = product_names(a.root)
    if not names:
        print("evidence product names: no product sources under app/, so the population of names this check is about "
              "is empty - nothing was checked, and that is not a clean tree")
        return 2
    found, latent, judged = scan(a.root, names)
    if a.list:
        for f, n, rid, tok in found + latent:
            print("%s:%d  %s  cites %s" % (f, n, rid, tok))
        return 0
    for f, n, rid, tok in found:
        print("::error file=tools/qa/%s,line=%d::row %s cites %s in its evidence cell, and the product's own source "
              "names that file - the emitter will look for it in this run's output directory, find nothing, and turn "
              "the row into NO-SIGNAL. Name the product file in the claim and the artifact in the evidence"
              % (f, n, rid, tok))
    # A COUNT WITH NO NAMES IS THE DEFECT THIS CHECK EXISTS TO FIND, ONE LEVEL UP. The two latent cells were counted in
    # the summary line and never printed, so a reader had "2 more" and nothing to look at. They are printed here with the
    # reason they are latent, and they are not errors: no evidence check runs on their emitter, so they break nothing
    # today - they would break the row the day that writer moves to the shared one.
    for f_, n_, rid_, tok_ in latent:
        print("::warning file=tools/qa/%s,line=%d::row %s cites %s in its evidence cell, and its emitter runs no "
              "evidence check, so the cell is latent today and would turn the row into NO-SIGNAL the day that writer "
              "moves to the shared one" % (f_, n_, rid_, tok_))
    if judged == 0:
        print("evidence product names: 0 call site(s) judged - a scan that looked at nothing is not a clean tree, so "
              "this is a red and not a pass")
        return 1
    if found:
        print("evidence product names: %d call site(s) judged, %d evidence cell(s) cite a product filename the row "
              "never wrote, against %d product name(s) the app's sources carry%s"
              % (judged, len(found), len(names),
                 "; %d more on an emitter that runs no evidence check (a resn, or a script's own res), which would "
                 "break the row if it ever moved to the shared one" % len(latent) if latent else ""))
        return 1
    print("evidence product names: %d call site(s) judged against %d product name(s), no evidence cell cites one the "
          "row never wrote%s" % (judged, len(names),
                                 "; %d latent on an emitter that runs no evidence check" % len(latent)
                                 if latent else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
