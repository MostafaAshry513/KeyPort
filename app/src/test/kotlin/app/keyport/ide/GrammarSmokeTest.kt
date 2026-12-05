package app.keyport.ide

import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
import io.github.rosemoe.sora.langs.textmate.registry.GrammarRegistry
import io.github.rosemoe.sora.langs.textmate.registry.provider.AssetsFileResolver
import io.github.rosemoe.sora.langs.textmate.registry.provider.FileResolver
import org.eclipse.tm4e.core.grammar.IStateStack
import org.eclipse.tm4e.core.grammar.IToken
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.InputStream
import java.time.Duration

/**
 * Every grammar that ships in assets/textmate, run against code a person would actually write.
 *
 * This is the test that would have caught the YAML family (four of the six files threw on the first
 * tokenize, and one marked every token invalid) and the CSS selector rule (every .css file threw,
 * including `a { color: red; }`). tm4e compiles a rule's regex when that rule is reached, not when
 * the file is loaded, so a grammar that loads cleanly can still throw on real content: loading is
 * not evidence, tokenizing a sample is.
 *
 * 1. [everyShippedScopeHasASample] - a grammar added to the asset JSON without a sample here fails,
 *    so new grammars cannot ship unexercised.
 * 2. [everyScopeTokenizesItsSample] - line by line with the same rule stack the editor uses, no
 *    exception anywhere.
 * 3. [noScopeMarksTheWholeSampleInvalid] - at most half the tokens may be `invalid.*`; a grammar
 *    that does not understand its own sample is broken even when it does not throw.
 * 4. [knownBrokenConstructsStayFixed] - the exact lines that used to throw.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class GrammarSmokeTest {

    // Real content per scope, not one-liners: docstrings, heredocs, media queries, block scalars.
    private val q3 = "\"\"\""

    private val samples: Map<String, String> = mapOf(
        "source.python" to """
            |${q3}Module docstring with a 'quote' inside.${q3}
            |import os
            |
            |@decorator(arg="x")
            |class Foo:
            |    ${q3}Class docstring.${q3}
            |
            |    def bar(self, a: int, b: str = "x") -> dict[str, int]:
            |        ${q3}Method docstring.${q3}
            |        s = f"value {a} and {b!r}"
            |        raw = r"raw\path"
            |        multi = ${q3}line one
            |        with "quote" inside
            |        ${q3}
            |        # \u062a\u0639\u0644\u064a\u0642 \u0639\u0631\u0628\u064a
            |        return {"k": a}
        """.trimMargin(),
        "source.shell" to """
            |#!/bin/sh
            |set -eu
            |name="world"
            |echo "hello ${'$'}name ${'$'}(date)"
            |cat <<EOF
            |heredoc ${'$'}name
            |EOF
            |if [ -f /tmp/x ]; then
            |  echo yes
            |fi
            |case "${'$'}1" in
            |  start) echo starting ;;
            |  *) echo other ;;
            |esac
        """.trimMargin(),
        "source.css" to """
            |/* comment */
            |@media (min-width: 600px) {
            |  .a > b:hover { color: #fff; }
            |}
            |.x { background: url("data:image/png;base64,iVBORw0KGgo="); }
        """.trimMargin(),
        "source.ts" to """
            |type U = string | number;
            |const f = <T,>(x: T): T => x;
            |const s = `hello ${'$'}{name} and ${'$'}{a + b}`;
            |using res = getRes();
            |class C { m(): void {} }
        """.trimMargin(),
        "source.js" to """
            |const a = [1, 2, 3].map((x) => x * 2);
            |function f({ a, b = 2 } = {}) { return a + b; }
            |// \u062a\u0639\u0644\u064a\u0642
        """.trimMargin(),
        "source.yaml" to """
            |version: 2
            |defaults: &base
            |  timeout: 30
            |prod:
            |  <<: *base
            |  name: prod
            |script: |
            |  line one
            |  line two
            |list: [1, 2, {a: b}]
        """.trimMargin(),
        "source.rust" to """
            |fn main() -> Result<(), Box<dyn Error>> {
            |    let v: Vec<u8> = vec![1, 2, 3];
            |    println!("{v:?}");
            |    Ok(())
            |}
        """.trimMargin(),
        "source.go" to """
            |package main
            |
            |import "fmt"
            |
            |func main() {
            |	s := []int{1, 2}
            |	fmt.Println(s)
            |}
        """.trimMargin(),
        "source.cpp" to """
            |#include <vector>
            |template <typename T> T id(T x) { return x; }
            |int main() {
            |    std::vector<int> v{1, 2};
            |    auto s = "str";
            |    return id(0);
            |}
        """.trimMargin(),
        "source.c" to """
            |#include <stdio.h>
            |int main(void) {
            |    printf("%d\n", 1);
            |    return 0;
            |}
        """.trimMargin(),
        "source.java" to """
            |package a;
            |import java.util.List;
            |public class A {
            |    public static void main(String[] args) {
            |        List<String> l = List.of("x");
            |        System.out.println(l);
            |    }
            |}
        """.trimMargin(),
        "source.kotlin" to """
            |package app
            |data class A(val x: Int)
            |fun main() {
            |    val a = A(1)
            |    println(a.copy(x = 2))
            |}
        """.trimMargin(),
        "source.json" to """
            |{"a": 1, "b": [true, null, "s"], "c": {"d": 1.5}}
        """.trimMargin(),
        "source.toml" to """
            |[package]
            |name = "x"
            |version = "0.1.0"
            |
            |[dependencies]
            |serde = { version = "1", features = ["derive"] }
        """.trimMargin(),
        "source.sql" to """
            |SELECT id, name FROM users WHERE id IN (1, 2) ORDER BY name LIMIT 10;
            |-- \u062a\u0639\u0644\u064a\u0642
        """.trimMargin(),
        "source.dockerfile" to """
            |FROM eclipse-temurin:17
            |RUN apt-get update && apt-get install -y git
            |COPY . /app
            |CMD ["/app/run"]
        """.trimMargin(),
        "text.xml" to """
            |<?xml version="1.0"?>
            |<root a="1"><child>text</child></root>
        """.trimMargin(),
        "text.html.basic" to """
            |<!doctype html>
            |<html><body><p class="a">text</p><script>let a = 1;</script></body></html>
        """.trimMargin(),
        "text.html.markdown" to """
            |# Title
            |
            |Some **bold** text and `code`.
            |
            |- item one
            |- item two
            |
            |```python
            |x = 1
            |```
        """.trimMargin(),
    )

    private fun shippedScopes(): Set<String> {
        val assets = RuntimeEnvironment.getApplication().assets
        val found = LinkedHashSet<String>()
        val re = Regex("\"scopeName\"\\s*:\\s*\"([^\"]+)\"")
        for (name in listOf("textmate/languages.json", "textmate/languages-extra.json")) {
            val text = assets.open(name).bufferedReader().use { it.readText() }
            for (m in re.findAll(text)) found.add(m.groupValues[1])
        }
        return found
    }

    private fun grammar(scope: String) =
        GrammarRegistry.getInstance().findGrammar(scope)
            ?: throw AssertionError("$scope is in the asset JSON but not registered after Syntax.init")

    private fun tokenize(scope: String, source: String): List<List<String>> {
        val g = grammar(scope)
        var stack: IStateStack? = null
        val out = ArrayList<List<String>>()
        for ((i, line) in source.split("\n").withIndex()) {
            val result = try {
                g.tokenizeLine(line, stack, Duration.ofSeconds(20))
            } catch (t: Throwable) {
                throw AssertionError("$scope threw on line ${i + 1} [${line}]: ${t.message?.lineSequence()?.first()}", t)
            }
            stack = result.ruleStack
            for (tok: IToken in result.tokens) out.add(tok.scopes)
        }
        return out
    }

    @Test
    fun everyShippedScopeHasASample() {
        Syntax.init(RuntimeEnvironment.getApplication(), "darcula")
        val missing = shippedScopes() - samples.keys
        assertTrue("no sample for: $missing", missing.isEmpty())
    }

    @Test
    fun everyScopeTokenizesItsSample() {
        Syntax.init(RuntimeEnvironment.getApplication(), "darcula")
        val failures = StringBuilder()
        for ((scope, sample) in samples) {
            try {
                tokenize(scope, sample)
            } catch (e: Throwable) {
                failures.append(e.message).append('\n')
            }
        }
        assertTrue("grammars threw on real samples:\n$failures", failures.isEmpty())
    }

    @Test
    fun noScopeMarksTheWholeSampleInvalid() {
        Syntax.init(RuntimeEnvironment.getApplication(), "darcula")
        val bad = StringBuilder()
        for ((scope, sample) in samples) {
            val tokens = tokenize(scope, sample)
            val invalid = tokens.count { it.lastOrNull()?.startsWith("invalid") == true }
            if (invalid * 2 >= tokens.size) bad.append("$scope: $invalid of ${tokens.size} tokens invalid\n")
        }
        assertTrue("a grammar does not understand its own sample:\n$bad", bad.isEmpty())
    }

    @Test
    fun knownBrokenConstructsStayFixed() {
        Syntax.init(RuntimeEnvironment.getApplication(), "darcula")

        // CSS: every file threw before the selector look-behind was rewritten as \K.
        tokenize("source.css", "a { color: red; }")

        // TypeScript: the using-statement end pattern used variable-length look-behind.
        tokenize("source.ts", "using res = getRes();")

        // YAML: the old family threw a ClassCastException on the first token, and 1.1 marked every
        // token invalid.illegal.unrecognized.yaml.
        val yaml = tokenize("source.yaml", "a: 1")
        assertTrue(
            "yaml key should scope as entity.name.tag.yaml, got $yaml",
            yaml.any { "entity.name.tag.yaml" in it },
        )

        // Python: a docstring must close, or the rest of the file is highlighted as a string.
        // Look for the import token itself: the last token of a file that ends in a newline is the
        // empty trailing line, which is plain source.python, and a scope is compared by prefix
        // ("keyword.control.import.python"), never by equality with "keyword".
        val py = tokenize("source.python", q3 + "doc" + q3 + "\nimport os\n")
        assertTrue(
            "import after a docstring was not a keyword: $py",
            py.any { scopes -> scopes.any { it.startsWith("keyword.control.import") } },
        )
    }

    /** A docstring that dies takes the rest of the file with it, so each case checks the code after it. */
    @Test
    fun pythonDocstringsCloseWhereTheyShould() {
        Syntax.init(RuntimeEnvironment.getApplication(), "darcula")
        val cases = listOf(
            // sample, scope prefix the next line of code must carry, what the case is
            Triple(q3 + "Doc." + q3 + "\nimport os\n", "keyword.control.import", "module docstring then import"),
            Triple(
                "class A:\n    " + q3 + "Doc." + q3 + "\n    def f(self):\n        return 1\n",
                "storage.type.function",
                "class docstring then method",
            ),
            Triple("s = " + q3 + "text" + q3 + "\nprint(s)\n", "support.function.builtin", "triple-quoted value assigned then used"),
            Triple("s = " + q3 + "he said \"hi\" and it's fine" + q3 + "\nprint(s)\n", "support.function.builtin", "triple-quoted value containing a quote"),
            Triple("s = '''text'''\nprint(s)\n", "support.function.builtin", "triple single quotes"),
        )
        val bad = StringBuilder()
        for ((sample, expected, what) in cases) {
            val tokens = tokenize("source.python", sample)
            val closed = tokens.any { scopes -> scopes.any { it.startsWith("string.quoted") } }
            val after = tokens.any { scopes -> scopes.any { it.startsWith(expected) } }
            if (!closed) bad.append("$what: no string scope at all\n")
            if (!after) bad.append("$what: code after it is not $expected: $tokens\n")
        }
        assertTrue("python docstrings:\n$bad", bad.isEmpty())
    }

    /**
     * A missing file or a scopeName that disagrees with the index throws inside GrammarRegistry, and
     * Syntax.kt wraps the whole load in runCatching, so one bad entry silently drops every grammar
     * after it in the list. This asserts each declared entry is a real file, declares the scope the
     * index claims, and actually came back from findGrammar.
     */
    @Test
    fun everyIndexedGrammarLoads() {
        Syntax.init(RuntimeEnvironment.getApplication(), "darcula")
        val assets = RuntimeEnvironment.getApplication().assets
        val problems = StringBuilder()

        // Grammar files are JSON except Kotlin, which is still a plist.
        fun declaredScope(body: String): String? =
            if (body.trimStart().startsWith("{")) {
                org.json.JSONObject(body).optString("scopeName").ifEmpty { null }
            } else {
                Regex("<key>scopeName</key>\\s*<string>([^<]+)</string>").find(body)?.groupValues?.get(1)
            }

        for (index in listOf("textmate/languages.json", "textmate/languages-extra.json")) {
            val text = assets.open(index).bufferedReader().use { it.readText() }
            val languages = org.json.JSONObject(text).getJSONArray("languages")
            if (languages.length() == 0) problems.append("$index: no entries\n")
            for (i in 0 until languages.length()) {
                val entry = languages.getJSONObject(i)
                val path = entry.optString("grammar")
                val scope = entry.optString("scopeName")
                val body = try {
                    assets.open(path).bufferedReader().use { it.readText() }
                } catch (e: Exception) {
                    problems.append("$index: $path is listed but missing (${e.message})\n")
                    continue
                }
                val declared = declaredScope(body)
                if (declared != scope) problems.append("$index: $path declares $declared but the index says $scope\n")
                if (GrammarRegistry.getInstance().findGrammar(scope) == null) {
                    problems.append("$index: $scope is listed but findGrammar returned null\n")
                }
            }
        }

        // index.json is the provenance index; its paths are relative to its own basePath.
        val idxText = assets.open("textmate/languages-extra/index.json").bufferedReader().use { it.readText() }
        val idx = org.json.JSONObject(idxText)
        val base = idx.optString("basePath", "textmate/languages-extra")
        val entries = idx.getJSONArray("languages")
        if (entries.length() == 0) problems.append("index.json: no entries\n")
        for (i in 0 until entries.length()) {
            val entry = entries.getJSONObject(i)
            val full = "$base/${entry.optString("path")}"
            val body = try {
                assets.open(full).bufferedReader().use { it.readText() }
            } catch (e: Exception) {
                problems.append("index.json: $full is listed but missing (${e.message})\n")
                continue
            }
            val declared = declaredScope(body)
            if (declared != entry.optString("scopeName")) {
                problems.append("index.json: $full declares $declared but the index says ${entry.optString("scopeName")}\n")
            }
        }

        assertTrue("index and assets disagree:\n$problems", problems.isEmpty())
    }
    /** Serves one synthetic index file and nothing else, so the test can build a broken index. */
    private class TextIndexResolver(private val path: String, private val body: String) : FileResolver {
        override fun resolveStreamByPath(path: String): InputStream? =
            if (path == this.path) body.byteInputStream() else null
    }

    /**
     * The silent-drop path: GrammarRegistry throws on a grammar file that is not there and on a
     * scopeName that disagrees with the index, and Syntax.init used to wrap the whole index in
     * runCatching, so one bad entry took every grammar listed after it down with it and nothing said
     * so. This index has two broken entries followed by two good ones; the good ones must still load.
     */
    @Test
    fun aBrokenEntryCostsOnlyThatEntry() {
        val assets = RuntimeEnvironment.getApplication().assets
        FileProviderRegistry.getInstance().addFileProvider(AssetsFileResolver(assets))
        val index = "test/broken-index.json"
        val body = """
            {"languages":[
              {"grammar":"textmate/does/not/exist.tmLanguage.json","name":"gone","scopeName":"source.gone"},
              {"grammar":"textmate/languages-extra/go/go.tmLanguage.json","name":"mismatch","scopeName":"source.mismatch"},
              {"grammar":"textmate/languages-extra/toml/toml.tmLanguage.json","name":"toml-after","scopeName":"source.toml"},
              {"grammar":"textmate/languages-extra/sql/sql.tmLanguage.json","name":"sql-after","scopeName":"source.sql"}
            ]}
        """.trimIndent()
        FileProviderRegistry.getInstance().addFileProvider(TextIndexResolver(index, body))

        val result = Syntax.loadGrammarIndex(index)

        assertEquals("the entries after the broken ones still loaded", listOf("source.toml", "source.sql"), result.loaded)
        assertEquals("only the two broken entries failed", listOf("source.gone", "source.mismatch"), result.failures.map { it.scopeName })
        assertTrue("every failure carries a reason", result.failures.all { it.reason.isNotBlank() })
        assertNotNull("source.toml did not register", GrammarRegistry.getInstance().findGrammar("source.toml"))
        assertNotNull("source.sql did not register", GrammarRegistry.getInstance().findGrammar("source.sql"))
    }
}
