# Syntax loader probe (for QA)

Tests the app's **own** grammar loader, `Syntax.loadGrammarIndex` (dev E patch 6, b6d3c28), against a
deliberately broken textmate tree. The other package in this delivery, `keyport-grammar-probe.tar.gz`,
tests the library call `GrammarRegistry.loadGrammars`; this one tests the code the app actually runs.

## Why the loader is sliced out of Syntax.kt

`Syntax.init` needs an Android `Context`, and `Syntax`'s other members pull in Compose, the editor
widgets and the LSP client. `extract_loader.py` cuts the loader out of the repo's own `Syntax.kt` at
run time (the data classes, `grammarSource`, `loadGrammarIndex`) plus `object MiniJson` out of
`Settings.kt`, and compiles exactly that. Nothing inside the slice is edited, and it is re-cut from
the repo on every run, so it follows later patches instead of drifting.

What this does not cover: `Syntax.init`'s wiring (`runCatching { loadGrammarIndex(...) }` and the
`ready` flag). Read the report for the one thing that matters there.

## Run

    ./run-syntax-probe.sh /path/to/KeyPort

Needs JDK 17+ (the language-textmate classes are Java 17 bytecode), kotlinc 1.9+, curl, unzip,
python3. Fetches language-textmate 0.24.4, gson 2.11.0, joni 2.2.6, jcodings 1.0.58 from Maven
Central on first run.

Three sections: clean tree, a grammar file deleted, an index entry with the wrong scopeName. For each
it prints what loaded, what failed and why, **what the app logged** (a recording `android.util.Log`
stub, so "it logs instead of swallowing" is checked and not assumed), and then tokenizes a one-line
sample per registered scope.

## Result on the seven-patch tree (b6d3c28 + 2473119)

    clean            loaded 9, failed 0, logged 0, all 9 tokenize
    grammar deleted  loaded 8, failed 1 (yaml, FileNotFoundException), logged 1, all 8 tokenize
    wrong scopeName  loaded 8, failed 1 (yaml, IllegalStateException), logged 1, all 8 tokenize

One language lost per broken entry, the other eight still registered and tokenizing, one log line per
failure naming the entry, the scope, the file and the reason. The same broken trees through the old
`GrammarRegistry.loadGrammars` lose 9 of 9 and 3 of 9 respectively.

## Two gaps this probe found

1. The two **index-level** failures (`index file not found`, `index has no languages list`) are put in
   `GrammarLoadResult` but never logged, and `Syntax.init` throws the result away
   (`runCatching { loadGrammarIndex(...) }`). A missing or corrupt index is therefore still silent.
   A per-entry failure is logged; an index-wide failure is not.
2. A missing `languageConfiguration` file does not fail the entry: deleting css's config still loaded
   and tokenized css. So a language can lose folding with nothing in the log. Not caused by this
   patch, but the loader cannot see it.

## Files

- `SyntaxProbe.kt` - the driver. `SyntaxProbeKt <assetsRoot> <indexPath> [scope...]`.
- `extract_loader.py` - cuts the loader and MiniJson out of the repo.
- `LogStub.kt` - `android.util.Log` that records calls.
- `LoggerStub.kt`, `AndroidStub.kt` - sora's `Logger` and `android.os.Build`.
- `run-syntax-probe.sh` - downloads, extracts, compiles, runs the three sections.

## Notes

- The extractor slices the loader out of Syntax.kt without its enclosing object. It copies the object's
  `val` constants (for example `TAG`, added in patch 9) into the slice; any other member the loader starts to use
  from the enclosing object has to be added the same way or the compile fails.
- Red control: the loader function does not exist on head, so the control for the drop rows is the library-level
  probe (GrammarRegistry.loadGrammars), which loses 9 of 9 and 3 of 9 on head.
- Measured on the nine-patch tree: all of the assert rows PASS, the clean tree logs zero lines. On the seven-patch tree
  the three index/languageConfiguration rows were red (logged 0); run with KR=1 on such a tree.
- assert-syntax-probe.sh reads the language count from the index; run run-syntax-probe.sh first, it builds ./work.
