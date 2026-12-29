#!/usr/bin/env python3
"""Check the completion keyword table against the highlighting grammars it claims to come from.

Reads app/src/main/kotlin/app/keyport/ide/KeywordTable.kt, loads each language's TextMate grammar from
app/src/main/assets/textmate/, and compares the two in both directions:

  the table's words     - how many the grammar carries as a keyword, how many it carries in another scope, and which
                          ones it does not contain at all (the hand-supplied part, printed so it is visible);
  the grammar's words   - every word in a keyword scope that the table does not offer, sorted into a category.

THE CATEGORIES ARE THE POINT. A missing word is not automatically a gap: most of c's are Doxygen tags and C11 atomic
type names, and a completion list that offers `@param` inside a C file is noise. So each missing word is filed as

  noise         a documentation tag (the grammar's doxygen, gtkdoc and parameter-direction scopes);
  not-a-keyword an operator, a type name or a modifier - a word the buffer or the language server supplies, or one
                that is punctuation rather than a name;
  decided-away  a word this table deliberately omits, with the reason recorded below;
  undecided     nobody decided. THIS LIST MUST BE EMPTY, and a non-empty one fails the check.

Fails on four things: a table that repeats a word; a word one language's table holds that another language reserves
and its own does not (the copy-paste shape, e.g. `static` in the shell table); an undecided word; and a scope the
script is told to check that has no grammar. Incompleteness is reported, not failed, as long as it is filed.
"""
import json
import os
import plistlib
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KT = os.path.join(ROOT, "app/src/main/kotlin/app/keyport/ide/KeywordTable.kt")
ASSETS = os.path.join(ROOT, "app/src/main/assets/textmate")

GRAMMAR = {
    "source.java": "java/syntaxes/java.tmLanguage.json",
    "source.kotlin": "kotlin/syntaxes/Kotlin.tmLanguage",
    "source.js": "javascript/syntaxes/JavaScript.tmLanguage.json",
    "source.ts": "languages-extra/typescript/TypeScript.tmLanguage.json",
    "source.tsx": "languages-extra/typescriptreact/TypeScriptReact.tmLanguage.json",
    "source.shell": "shell/syntaxes/shell-unix-bash.tmLanguage.json",
    "source.go": "languages-extra/go/go.tmLanguage.json",
    "source.lua": "languages-extra/lua/lua.tmLanguage.json",
    "source.rust": "languages-extra/rust/rust.tmLanguage.json",
    "source.c": "languages-extra/c/c.tmLanguage.json",
    "source.cpp": "languages-extra/cpp/cpp.tmLanguage.json",
    "source.php": "languages-extra/php/php.tmLanguage.json",
    "source.groovy": "languages-extra/groovy/groovy.tmLanguage.json",
    "source.ruby": "languages-extra/ruby/ruby.tmLanguage.json",
}

KEYWORD_SCOPES = ("keyword", "storage", "constant.language")
NOT_KEYWORDS = ("documentation", "javadoc", "comment")
DOC_SCOPES = ("doxygen", "gtkdoc", "documentation", "parameter.direction")
TYPE_SCOPES = ("keyword.operator", "storage.type", "storage.modifier", "support.type", "constant.other")
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")

# CSS IS JUDGED IN KOTLIN, NOT HERE, AND THIS COMMENT IS THE ONLY PLACE THAT SAYS SO. The css table is the grammar's
# own property-names alternation, its property-keywords alternation and the at-rule names from its own captures, and
# KeywordTableTest asserts set equality against all three by reading the asset - an exactness this checker cannot
# express, because css's words live in `support.type` and `support.constant` scopes rather than in a keyword scope, so
# adding css to GRAMMAR would report every word as undecided. A table the checker skips looks exactly like a table the
# checker passed; this is the difference written down.
#
# DECIDED AWAY FOR CSS, recorded rather than quietly dropped: the grammar's 59 list-style-type values (arabic-indic,
# cjk-decimal, ...) and its font family names (arial, courier, ...) are values only after one property name, and the
# popup knows the scope rather than the declaration, so in every other value position they are noise; the vendored
# property-value pattern is a regex over vendor prefixes (-webkit-, -moz-, ...) and enumerates no words to copy.

# Words this table leaves out on purpose, with the reason. Every one is a word the grammar has in a keyword scope, so
# leaving it here is a decision and not an oversight.
DECIDED_AWAY = {
    "goto": "the javascript grammar carries it from java's reserved list; it is not an ECMAScript word",
    "end": "bash has no `end`; the shell grammar carries it for other shells",
    "TRUE": "a legacy C macro, not a keyword; `true` and `false` come from stdbool and are in the table",
    "FALSE": "a legacy C macro, not a keyword",
    "become": "reserved in rust and never written; offering it teaches nothing",
    "do": "reserved in rust and never written",
    "final": "reserved in rust and never written",
    "gen": "reserved in rust and never written",
    "macro": "reserved in rust and never written",
    "override": "reserved in rust and never written",
    "priv": "reserved in rust and never written",
    "try": "reserved in rust for try blocks, which are unstable; not a word to offer",
    "typeof": "reserved in rust and never written",
    "unsized": "reserved in rust and never written",
    "virtual": "reserved in rust and never written",
    # Lua's grammar scopes the standard library's globals as constants. They are values a program reads, not words the
    # language reserves, and a popup that offers `maxinteger` where a reader wanted `local` is noise.
    "config": "a stdlib global (package.config), not a keyword",
    "cpath": "a stdlib global (package.cpath), not a keyword",
    "huge": "a stdlib global (math.huge), not a keyword",
    "loaded": "a stdlib global (package.loaded), not a keyword",
    "loaders": "a stdlib global (package.loaders), not a keyword",
    "maxinteger": "a stdlib global (math.maxinteger), not a keyword",
    "mininteger": "a stdlib global (math.mininteger), not a keyword",
    "path": "a stdlib global (package.path), not a keyword",
    "pi": "a stdlib global (math.pi), not a keyword",
    "preload": "a stdlib global (package.preload), not a keyword",
    "searchers": "a stdlib global (package.searchers), not a keyword",
    "stderr": "a stdlib global (io.stderr), not a keyword",
    "stdin": "a stdlib global (io.stdin), not a keyword",
    "stdout": "a stdlib global (io.stdout), not a keyword",
    "elif": "a preprocessor directive, not a keyword",
    "elifdef": "a preprocessor directive, not a keyword",
    "elifndef": "a preprocessor directive, not a keyword",
    # PHP's grammar highlights the legacy aliases and the docblock pseudo-types beside the real type names. The
    # canonical spellings (int, float, bool, string, callable, resource) are in the table; these are the other half of
    # the same alternation, and offering `integer` next to `int` teaches the wrong one.
    "boolean": "a legacy alias of bool, which the table carries",
    "double": "a legacy alias of float, which the table carries",
    "integer": "a legacy alias of int, which the table carries",
    "callback": "a docblock pseudo-type, not a name PHP accepts in a signature",
    "exception": "a docblock pseudo-type, not a name PHP accepts in a signature",
    "read": "PHP 8.4 property hooks: `read` is only special inside a hook, not a reserved word",
    "write": "PHP 8.4 property hooks: `write` is only special inside a hook, not a reserved word",
    # Soft-reserved: usable as a class name today, with the manual discouraging it rather than forbidding it.
    "enum": "soft-reserved in PHP: legal as a class name today",
    "resource": "soft-reserved in PHP: legal as a class name today, and a docblock type rather than a declaration",
    "numeric": "soft-reserved in PHP and not a type PHP accepts in a signature",
    "non-sealed": "a compound token, not an identifier: a popup row that inserts it as one word is not a name",
    # RUBY'S GRAMMAR SCOPES ITS BUILTIN METHODS AS KEYWORDS. Ruby's own keyword list does not include any of them - they
    # are methods on Kernel, Module or Object, so a program may use the names freely, and a keyword table that absorbed
    # them would stop being a table of reserved words. Each one is filed here with what it actually is, so the next
    # reader can see the decision rather than a gap. If a list of Ruby's builtin methods is wanted at the popup, that is
    # a different list with a different source, not this one.
    "alias_method": "a Module method, not a reserved word",
    "attr": "a Module method, not a reserved word",
    "attr_accessor": "a Module method, not a reserved word",
    "attr_reader": "a Module method, not a reserved word",
    "attr_writer": "a Module method, not a reserved word",
    "module_function": "a Module method, not a reserved word",
    "private_class_method": "a Module method, not a reserved word",
    "public_class_method": "a Module method, not a reserved word",
    "refine": "a Module method, not a reserved word",
    "using": "a Module method, not a reserved word",
    "prepend": "a Module method, not a reserved word",
    "include": "a Module method, not a reserved word",
    "extend": "a Kernel method, not a reserved word",
    "initialize": "a method every object has, not a reserved word",
    "raise": "a Kernel method, not a reserved word",
    "fail": "a Kernel method, not a reserved word",
    "throw": "a Kernel method, not a reserved word",
    "catch": "a Kernel method, not a reserved word",
    "loop": "a Kernel method, not a reserved word",
    "block_given": "a Kernel method, not a reserved word",
    "iterator": "the grammar's word for the iterator methods, not a reserved word",
    "new": "a class method every class has, not a reserved word",
    "private": "a Module method in ruby, not a reserved word: the language's own keyword list excludes it",
    "protected": "a Module method in ruby, not a reserved word",
    "public": "a Module method in ruby, not a reserved word",
    # The grammar's own spelling of the magic constants: the checker's word extractor splits `__CLASS__` at its
    # underscores, so it files the inner word. The table carries the spelling a person types.
    "CLASS": "the grammar's inner word for __CLASS__, which the table carries",
    "DIR": "the grammar's inner word for __DIR__, which the table carries",
    "FILE": "the grammar's inner word for __FILE__, which the table carries",
    "FUNCTION": "the grammar's inner word for __FUNCTION__, which the table carries",
    "LINE": "the grammar's inner word for __LINE__, which the table carries",
    "METHOD": "the grammar's inner word for __METHOD__, which the table carries",
    "NAMESPACE": "the grammar's inner word for __NAMESPACE__, which the table carries",
}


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
    """The grammar's words and, for each, the keyword-ish scopes it appeared in."""
    rs = []
    doc = load(path)
    rules(doc.get("repository", {}), rs)
    rules(doc.get("patterns", []), rs)
    every, scopes = set(), {}
    for name, rx in rs:
        ws = words_in(rx)
        every.update(ws)
        if name.startswith(KEYWORD_SCOPES) and not any(b in name for b in NOT_KEYWORDS):
            for w in ws:
                scopes.setdefault(w, set()).add(name)
    return every, scopes


def tables():
    """The Kotlin tables, with a `X + listOf(...)` or `(X - listOf(...)) + listOf(...)` composition resolved.

    Read line by line rather than with one regex: the composition is the part that carries the C words into CPP, and a
    pattern that misses it silently reports an empty table as if it were a clean one.
    """
    src = open(KT).read()
    exprs, order = {}, []
    name, buf = None, None
    for line in src.splitlines():
        m = re.match(r"\s*private val (\w+) = (.*)$", line)
        if m and buf is None:
            name, buf = m.group(1), [m.group(2)]
            continue
        if buf is not None:
            if line == "    )":
                exprs[name] = " ".join(buf + [")"])
                order.append(name)
                name, buf = None, None
            else:
                buf.append(line.strip())
    resolved = {}
    for n in order:
        expr = exprs[n]
        base = re.match(r"\(?(\w+)", expr)
        words = list(resolved.get(base.group(1), [])) if base else []
        for minus in re.findall(r"- listOf\(([^)]*)\)", expr):
            words = [w for w in words if w not in re.findall(r'"([^"]+)"', minus)]
        for plus in re.findall(r"\+ listOf\(([^)]*)\)", expr):
            words += re.findall(r'"([^"]+)"', plus)
        if not re.findall(r"[+-] listOf", expr):
            words += re.findall(r'"([^"]+)"', expr)
        resolved[n] = words
    scope_to_val = dict(re.findall(r'"(source\.[\w.]+)" -> (\w+)', src))
    return resolved, scope_to_val


def classify(word, scopes):
    if any(s in sc for sc in scopes for s in DOC_SCOPES):
        return "noise"
    if any(sc.startswith(TYPE_SCOPES) for sc in scopes):
        return "not-a-keyword"
    if word in DECIDED_AWAY:
        return "decided-away"
    return "undecided"


FORBIDDEN = {
    "source.shell": ["static", "class", "fun", "fn", "def", "void", "public", "private", "new", "val"],
    "source.java": ["fun", "fn", "def", "func", "val", "let", "mut", "pub", "impl", "trait"],
    "source.kotlin": ["fn", "def", "func", "mut", "pub", "impl", "trait"],
    "source.rust": ["fun", "def", "func", "val", "var"],
    "source.go": ["fun", "def", "fn", "val", "impl"],
    "source.lua": ["fun", "fn", "func", "def", "val", "impl", "class", "static"],
    "source.js": ["fun", "fn", "func", "impl", "trait", "pub"],
    "source.ts": ["fun", "fn", "func", "impl", "trait", "pub", "self", "mut"],
    "source.tsx": ["fun", "fn", "func", "impl", "trait", "pub", "self", "mut"],
    "source.c": ["fun", "fn", "func", "val", "impl", "trait", "pub"],
    "source.cpp": ["fun", "fn", "func", "impl", "trait", "pub"],
    "source.php": ["fun", "func", "val", "let", "mut", "pub", "impl", "def"],
    "source.groovy": ["fun", "fn", "func", "val", "let", "mut", "pub", "impl", "trait"],
    "source.ruby": ["fun", "fn", "func", "val", "let", "mut", "pub", "impl", "trait"],
}


def main():
    table_words, scope_to_val = tables()
    bad = 0
    for scope, path in GRAMMAR.items():
        val = scope_to_val.get(scope)
        if not val:
            print("%-18s FAIL no table is mapped to this scope" % scope)
            bad += 1
            continue
        words = table_words.get(val, [])
        dup = sorted({w for w in words if words.count(w) > 1})
        if dup:
            print("%-18s FAIL repeats %s" % (scope, ", ".join(dup)))
            bad += 1
        every, scopes = grammar_words(os.path.join(ASSETS, path))
        in_kw = [w for w in words if w in scopes]
        in_other = [w for w in words if w not in scopes and w in every]
        absent = [w for w in words if w not in every]
        filed = {"noise": [], "not-a-keyword": [], "decided-away": [], "undecided": []}
        for w in sorted(w for w in scopes if w not in set(words)):
            filed[classify(w, scopes[w])].append(w)
        print("%-18s %3d words: %3d keyword-scope, %3d elsewhere in the grammar, %2d hand-supplied"
              % (scope, len(words), len(in_kw), len(in_other), len(absent)))
        if absent:
            print("   hand-supplied: %s" % ", ".join(absent))
        print("   grammar words not offered: %d noise, %d not-a-keyword, %d decided-away, %d undecided"
              % (len(filed["noise"]), len(filed["not-a-keyword"]), len(filed["decided-away"]), len(filed["undecided"])))
        if filed["undecided"]:
            print("   UNDECIDED, and this list must be empty: %s" % ", ".join(filed["undecided"]))
            bad += 1
        strays = [w for w in FORBIDDEN.get(scope, []) if w in words]
        if strays:
            print("   FAIL offers %s, which %s does not reserve" % (", ".join(strays), scope))
            bad += 1
    print()
    print("RESULT:", "FAIL" if bad else "OK")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
