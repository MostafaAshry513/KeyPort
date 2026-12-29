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

# Words this table leaves out on purpose, with the reason. Every one is a word the grammar has in a keyword scope, so
# leaving it here is a decision and not an oversight.
# A TABLE WHOSE AUTHORITY IS THE GRAMMAR BUT WHOSE CHECK IS IN KOTLIN, with the reason this checker cannot run it: a
# Dockerfile's instructions are an uppercase (?i:) alternation rather than a keyword-scoped word list, so grammar_words
# returns nothing for that grammar and adding the scope to GRAMMAR would report every word as undecided. KeywordTableTest
# reads the asset and asserts set equality instead - and a table this checker skips looks exactly like a table it passed,
# so the difference is written down here.
# A SCOPE THE CHECKER CANNOT READ AT ALL, with the reason, and the Kotlin test that judges it instead. It is EMPTY now:
# dockerfile and makefile were here because their words live in capture-named groups, and CAPTURED below reads those, so
# both are compared here rather than exempted. It stays as the place to record a grammar that genuinely cannot be read.
JUDGED_IN_KOTLIN = {}


# A GRAMMAR THAT NAMES ITS CAPTURES INSTEAD OF ITS RULES. The keyword walk above reads a node's `name`, and these two
# grammars leave it empty: the words live in groups the captures label (`"1": keyword.control.dockerfile`). So they were
# invisible - the tables were recorded as "judged in Kotlin" and NOTHING COMPARED THEM, which is the same shape as a
# checker that skips a table and looks like one that passed. This reads the same assets by capture.
CAPTURED = {
    "source.dockerfile": "languages-extra/dockerfile/docker.tmLanguage.json",
    "source.makefile": "languages-extra/make/make.tmLanguage.json",
}

# A PREFIX-OPTIONAL SPELLING CANNOT BE ENUMERATED, and make spells include that way: `([s\-]?include)` is ONE group and
# three directives - include, sinclude, -include. Expanding it here, from the grammar's own syntax rather than from the
# table, keeps this a check: the table must carry all three spellings and no fourth.
GROUP_EXPANSIONS = {
    "source.makefile": {r"[s\-]?include": ["include", "sinclude", "-include"]},
}

# WORDS THE GRAMMAR SPELLS OUTSIDE ANY GROUP, so no extractor can pull them out of the syntax: make's `else` is a bare
# word in `^\s*else(?=\s)`. Named here with the pattern that spells it, which is still a check - the table has to agree
# with this list, and this list is read off the grammar rather than off the table.
UNGROUPED_SPELLINGS = {
    "source.makefile": ["else"],
}
# THE FOUR TABLES THAT ARE JUDGED BY CITATION RATHER THAN BY A GRAMMAR SCOPE, with the page each list was read from and
# the grammar that does not enumerate it. This checker cannot judge them the way it judges php or ruby: reading these
# grammars' keyword- and storage-scoped patterns yields 43 words for C#, 33 for Dart, 9 for Swift and 2 for PowerShell,
# because their keywords are single words inside lookahead-guarded patterns, inside begin/end blocks named with a meta
# scope, or cmdlet verbs under support.function. So the table's authority is the language's own page, and this dict is
# where that is recorded - a table the checker skips looks exactly like a table the checker passed.
CITED = {
    "source.cs": ("CSHARP", "https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/",
                  "languages-extra/csharp/csharp.tmLanguage.json"),
    "source.dart": ("DART", "https://dart.dev/language/keywords",
                    "languages-extra/dart/dart.tmLanguage.json"),
    "source.swift": ("SWIFT",
                     "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/lexicalstructure/",
                     "languages-extra/swift/swift.tmLanguage.json"),
    "source.powershell": ("POWERSHELL",
                          "https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_reserved_words",
                          "languages-extra/powershell/powershell.tmLanguage.json"),
}


DECIDED_AWAY = {
    "AS": "a clause inside FROM (`FROM base AS build`), never the first token of a line, so it is not an instruction",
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


def captured_words(path, scope):
    """The words a grammar spells inside a group a CAPTURE names, when the rule itself carries no name."""
    doc = load(path)
    out = {}
    def walk(node):
        if isinstance(node, dict):
            names = set()
            for field in ("captures", "beginCaptures", "endCaptures"):
                caps = node.get(field) or {}
                names |= {str(v.get("name", "")) for v in caps.values() if isinstance(v, dict)}
            if any(n.startswith(KEYWORD_SCOPES) for n in names):
                # `end` too: a block's closing directive is the END of the rule that opens it, which is where make keeps
                # `endef` and `endif`.
                for key in ("match", "begin", "end"):
                    rx = node.get(key)
                    if not isinstance(rx, str):
                        continue
                    for w in words_in(rx):
                        out.setdefault(w, set()).update(n for n in names if n)
                    for grp, words in GROUP_EXPANSIONS.get(scope, {}).items():
                        if "(%s)" % grp in rx:
                            for w in words:
                                out.setdefault(w, set()).update(n for n in names if n)
            for v in node.values():
                walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)
    walk(doc)
    for w in UNGROUPED_SPELLINGS.get(scope, []):
        out.setdefault(w, set()).add("keyword.control.%s (spelled outside any group)" % scope.split(".")[-1])
    return out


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
    for scope, path in CAPTURED.items():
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
        caps = captured_words(os.path.join(ASSETS, path), scope)
        offered = set(words)
        absent = [w for w in words if w not in caps]
        filed = {"noise": [], "not-a-keyword": [], "decided-away": [], "undecided": []}
        for w in sorted(w for w in caps if w not in offered):
            filed[classify(w, caps[w])].append(w)
        print("%-18s %3d words: %3d from capture-named alternations, %2d hand-supplied"
              % (scope, len(words), len([w for w in words if w in caps]), len(absent)))
        if absent:
            print("   hand-supplied: %s" % ", ".join(absent))
        print("   grammar words not offered: %d noise, %d not-a-keyword, %d decided-away, %d undecided"
              % (len(filed["noise"]), len(filed["not-a-keyword"]), len(filed["decided-away"]), len(filed["undecided"])))
        if filed["undecided"]:
            print("   UNDECIDED, and this list must be empty: %s" % ", ".join(filed["undecided"]))
            bad += 1
    for scope, why in sorted(JUDGED_IN_KOTLIN.items()):
        print("%-18s judged by KeywordTableTest: %s" % (scope, why))
    # THE CITED TABLES: named with their source, and diffed against the grammar where the grammar enumerates anything.
    # The diff is INFO rather than a failure because neither source is wrong - the grammar carries words the page marks
    # as contextual, and the page carries words the grammar handles by pattern. What it is for is drift: a word that
    # appears in one and not the other is the only signal either list can give that it has rotted.
    for scope, (val, url, grammar) in sorted(CITED.items()):
        words = table_words.get(val, [])
        print("%-18s %3d cited words from %s" % (scope, len(words), url))
        try:
            every, scopes = grammar_words(os.path.join(ASSETS, grammar))
        except Exception as e:  # the grammar is not in this tree yet
            print("   the grammar is not in the tree (%s), so there is no diff to run" % e.__class__.__name__)
            continue
        gw = {w for w, sc in scopes.items() if any(k in sc for k in KEYWORD_SCOPES)}
        # ONE VERDICT PER TABLE, so a reader can see at a glance which tables can drift silently and which cannot:
        # "citation only" means there is no second source and therefore no drift signal, "agree" means both sources
        # were consulted and say the same thing, "differ" names the words. One sentence for all four told a reader
        # which of the three applied to none of them.
        if not gw:
            print("   sources: citation only - the grammar enumerates no keyword-scoped word")
        elif set(words) == gw:
            print("   sources: citation and grammar agree (%d words each)" % len(gw))
        else:
            print("   sources: citation and grammar differ - only in the grammar %s, only in the table %s"
                  % (sorted(gw - set(words))[:8], sorted(set(words) - gw)[:8]))
    print()
    print("RESULT:", "FAIL" if bad else "OK")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
