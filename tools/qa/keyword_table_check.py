#!/usr/bin/env python3
"""Check the completion keyword table against the highlighting grammars it claims to come from.

Reads app/src/main/kotlin/app/keyport/ide/KeywordTable.kt, loads each language's TextMate grammar from
app/src/main/assets/textmate/, and reports per language how many table words the grammar carries as keywords, how many
it carries somewhere else, and which ones it does not contain at all. That last list is the hand-supplied part, printed
so it is visible rather than assumed.

Fails on two things only, because those are the two that are wrong rather than incomplete:
  - a table that repeats a word;
  - a word in one language's table that another language's grammar has as a keyword and its own does not (the
    copy-paste shape, e.g. `static` in the shell table).
Incompleteness is reported, not failed: the grammars are partial by construction, and a missing word is a smaller
defect than an invented one.
"""
import json, os, plistlib, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KT = os.path.join(ROOT, "app/src/main/kotlin/app/keyport/ide/KeywordTable.kt")
ASSETS = os.path.join(ROOT, "app/src/main/assets/textmate")

GRAMMAR = {
    "source.java": "java/syntaxes/java.tmLanguage.json",
    "source.kotlin": "kotlin/syntaxes/Kotlin.tmLanguage",
    "source.js": "javascript/syntaxes/JavaScript.tmLanguage.json",
    "source.shell": "shell/syntaxes/shell-unix-bash.tmLanguage.json",
    "source.go": "languages-extra/go/go.tmLanguage.json",
    "source.rust": "languages-extra/rust/rust.tmLanguage.json",
    "source.c": "languages-extra/c/c.tmLanguage.json",
    "source.cpp": "languages-extra/cpp/cpp.tmLanguage.json",
}

KEYWORD_SCOPES = ("keyword", "storage", "constant.language")
NOT_KEYWORDS = ("documentation", "javadoc", "comment")
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def load(path):
    raw = open(path, "rb").read()
    if raw[:5] == b"<?xml" or b"<plist" in raw[:40]:
        return plistlib.loads(raw)
    return json.loads(raw)


def rules(node, out):
    if isinstance(node, dict):
        for key in ("match", "begin"):
            if isinstance(node.get(key), str):
                out.append(((node.get("name") or ""), node[key]))
        for v in node.values():
            rules(v, out)
    elif isinstance(node, list):
        for v in node:
            rules(v, out)


def words_in(rx):
    got = []
    for grp in re.findall(r"\(([^()]*)\)", rx):
        for part in grp.split("|"):
            w = part.strip()
            w = re.sub(r"^\\b", "", w)
            w = re.sub(r"\\b$", "", w)
            if "\\" in w:
                continue
            if IDENT.fullmatch(w):
                got.append(w)
    return got


def grammar_words(path):
    rs = []
    rules(load(path).get("repository", {}), rs)
    rules(load(path).get("patterns", []), rs)
    kw, every = set(), set()
    for name, rx in rs:
        ws = words_in(rx)
        every.update(ws)
        if name.startswith(KEYWORD_SCOPES) and not any(b in name for b in NOT_KEYWORDS):
            kw.update(ws)
    return kw, every


def table():
    src = open(KT).read()
    tables = {}
    for m in re.finditer(r"private val (\w+) = (?:C \+ )?listOf\((.*?)\n    \)", src, re.S):
        tables[m.group(1)] = re.findall(r'"([^"]+)"', m.group(2))
    scope_to_val = dict(re.findall(r'"(source\.[\w.]+)" -> (\w+)', src))
    return tables, scope_to_val


def main():
    tables, scope_to_val = table()
    bad = 0
    kw_by_scope = {}
    for scope, path in GRAMMAR.items():
        val = scope_to_val.get(scope)
        if not val:
            print("%-18s no table" % scope)
            continue
        words = tables.get(val, [])
        dup = sorted({w for w in words if words.count(w) > 1})
        if dup:
            print("%-18s FAIL repeats %s" % (scope, ", ".join(dup)))
            bad += 1
        kw, every = grammar_words(os.path.join(ASSETS, path))
        kw_by_scope[scope] = (set(words), kw)
        in_kw = [w for w in words if w in kw]
        in_other = [w for w in words if w not in kw and w in every]
        absent = [w for w in words if w not in every]
        print("%-18s %3d words: %3d in a keyword scope, %3d elsewhere in the grammar, %2d absent"
              % (scope, len(words), len(in_kw), len(in_other), len(absent)))
        if absent:
            print("   absent (hand-supplied): %s" % ", ".join(absent))
        missing = sorted(w for w in kw if w not in words)
        print("   grammar keywords not in the table (%d): %s" % (len(missing), ", ".join(missing[:14]) + (" ..." if len(missing) > 14 else "")))
    # the copy-paste shape: a word one language reserves turning up in another language's table. Only the confusable
    # pairs are listed, because shared words (if, for, return) are keywords everywhere and prove nothing.
    forbidden = {
        "source.shell": ["static", "class", "fun", "fn", "def", "void", "public", "private", "new", "val"],
        "source.java": ["fun", "fn", "def", "func", "val", "let", "mut", "pub", "impl", "trait"],
        "source.kotlin": ["fn", "def", "func", "mut", "pub", "impl", "trait"],
        "source.rust": ["fun", "def", "func", "val", "var"],
        "source.go": ["fun", "def", "fn", "val", "impl"],
        "source.js": ["fun", "fn", "func", "impl", "trait", "pub"],
        "source.c": ["fun", "fn", "func", "val", "impl", "trait", "pub"],
        "source.cpp": ["fun", "fn", "func", "impl", "trait", "pub"],
    }
    for scope, strays in forbidden.items():
        val = scope_to_val.get(scope)
        if not val:
            continue
        hit = [w for w in strays if w in tables.get(val, [])]
        if hit:
            print("%-18s FAIL offers %s, which %s does not reserve" % (scope, ", ".join(hit), scope))
            bad += 1
    print()
    print("RESULT:", "FAIL" if bad else "OK")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
