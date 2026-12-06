#!/usr/bin/env python3
"""Slice the grammar-index loader out of the repo's own Syntax.kt (and object MiniJson out of
Settings.kt) so the probe compiles the app's real loader without Syntax's Compose/editor members.

    ./extract_loader.py <repo-root> <out-dir>
"""
import sys, os

repo, out = sys.argv[1], sys.argv[2]
syntax = os.path.join(repo, "app/src/main/kotlin/app/keyport/ide/Syntax.kt")
settings = os.path.join(repo, "app/src/main/kotlin/app/keyport/ide/Settings.kt")

src = open(syntax).read().split("\n")
try:
    start = next(i for i, l in enumerate(src) if "One index entry that did not load" in l)
except StopIteration:
    sys.exit("Syntax.kt has no loadGrammarIndex block; has the loader moved?")
end = next(i for i, l in enumerate(src) if l.startswith("    fun setTheme"))
block = src[start:end]
while block and not block[-1].strip():
    block.pop()

# The slice loses the enclosing object, so a constant the loader uses from it has to come along. Only TAG is
# copied (patch 9), and only its one-line declaration; anything else the slice needs fails the compile loudly.
import re
consts = []
if any(re.search(r"\bTAG\b", l) for l in block):
    d = [l for l in src[:start] if re.match(r"^    (private |internal )?(const )?val TAG\b.*=.*$", l)]
    if not d:
        sys.exit("the loader uses TAG but Syntax.kt has no one-line 'val TAG = ...' before it")
    consts = d[:1]
header = '''package app.keyport.ide

// Slice of app/src/main/kotlin/app/keyport/ide/Syntax.kt produced by extract_loader.py: the grammar
// index loader and the two data classes it returns. Syntax's other members are left out because they
// pull in Compose and the editor widgets. Nothing inside the slice is edited.

import android.util.Log
import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
import io.github.rosemoe.sora.langs.textmate.registry.GrammarRegistry
import io.github.rosemoe.sora.langs.textmate.registry.model.DefaultGrammarDefinition
import org.eclipse.tm4e.core.registry.IGrammarSource
import java.io.FileNotFoundException

object SyntaxLoaderExtract {
'''
open(os.path.join(out, "SyntaxLoaderExtract.kt"), "w").write(header + "\n".join(consts) + "\n" + "\n".join(block) + "\n}\n")

# object MiniJson lives in Settings.kt; slice it with a quote/comment-aware brace counter
text = open(settings).read()
i = text.index("object MiniJson {")
depth = 0
j = i
state = None
n = len(text)
while j < n:
    c = text[j]
    if state == '"':
        if c == "\\":
            j += 2
            continue
        if c == '"':
            state = None
    elif state == "'":
        if c == "\\":
            j += 2
            continue
        if c == "'":
            state = None
    elif state == "//":
        if c == "\n":
            state = None
    elif state == "/*":
        if text.startswith("*/", j):
            state = None
            j += 2
            continue
    else:
        if c == '"':
            state = '"'
        elif c == "'":
            state = "'"
        elif text.startswith("//", j):
            state = "//"
        elif text.startswith("/*", j):
            state = "/*"
            j += 2
            continue
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                j += 1
                break
    j += 1
open(os.path.join(out, "MiniJsonExtract.kt"), "w").write(
    "package app.keyport.ide\n\n// Slice of `object MiniJson` from Settings.kt, produced by extract_loader.py.\n"
    + text[i:j] + "\n")
print("extracted loader (%d lines) and MiniJson (%d chars)" % (len(block), j - i))
