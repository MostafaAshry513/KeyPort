package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * DUPLICATE KEYS AND DUPLICATE TABLES IN TOML, and the boundary of what this checker will say.
 *
 * The two findings are the ones that are exact on the text. The legal shapes that look like duplicates - the same key in
 * two tables, a repeated `[[array]]`, a `b = 1` line inside a multi-line string, a key named `"a=b"` - are test cases
 * here first, because a checker that reds a correct file is worse than no checker.
 */
class TomlDiagnosticsTest {
    @Test fun theSameKeyTwiceInOneTableIsAnError() {
        val d = Diagnostics.checkToml("a = 1\nb = 2\na = 3\n")
        assertEquals(1, d.size)
        assertEquals(2, d.single().line)
        assertEquals(0, d.single().col)
        assertEquals(1, d.single().severity)
        assertEquals("toml", d.single().source)
        assertEquals("TOML-DUP", d.single().code)
    }

    @Test fun theSameKeyInTwoTablesIsTwoKeys() {
        assertTrue(Diagnostics.checkToml("[a]\nk = 1\n[b]\nk = 2\n").isEmpty())
        assertTrue(Diagnostics.checkToml("k = 0\n[a]\nk = 1\n").isEmpty())
    }

    @Test fun aTableDeclaredTwiceIsAnErrorButAnArrayTableMayRepeat() {
        val d = Diagnostics.checkToml("[a]\nk = 1\n[a]\nm = 2\n")
        assertEquals(2, d.single().line)
        assertTrue(Diagnostics.checkToml("[[items]]\nn = 1\n[[items]]\nn = 2\n").isEmpty())
    }

    @Test fun aDuplicateInsideAMultiLineStringIsContent() {
        // The two `b = 1` lines are inside the value, not assignments; a checker that read them would red a correct file.
        assertTrue(Diagnostics.checkToml("a = \"\"\"\nb = 1\nb = 2\n\"\"\"\n").isEmpty())
        assertTrue(Diagnostics.checkToml("a = '''\nb = 1\nb = 2\n'''\n").isEmpty())
    }

    @Test fun keysInsideAnInlineTableInAnArrayAreNotTheOuterTablesKeys() {
        assertTrue(Diagnostics.checkToml("a = [\n  {b = 1},\n  {b = 2},\n]\n").isEmpty())
        assertTrue(Diagnostics.checkToml("a = { b = 1 }\nb = 2\n").isEmpty())
    }

    @Test fun commentsAndQuotedTextDoNotRegisterKeys() {
        assertTrue(Diagnostics.checkToml("# a = 1\na = 2\n").isEmpty())
        assertTrue(Diagnostics.checkToml("a = \"x # y\"\nb = 2\n").isEmpty())
        // A quoted key that contains the separator is still one key, and a second one is a duplicate.
        val d = Diagnostics.checkToml("\"a=b\" = 1\n\"a=b\" = 2\n")
        assertEquals(1, d.single().line)
    }

    @Test fun indentationAndDottedKeysArePartOfTheKey() {
        val d = Diagnostics.checkToml("  a = 1\n  a = 2\n")
        assertEquals(1, d.single().line)
        assertTrue(Diagnostics.checkToml("a.b = 1\na.c = 2\n").isEmpty())
        assertEquals(1, Diagnostics.checkToml("a.b = 1\na.b = 2\n").single().line)
    }

    @Test fun aFileWithNothingToSayIsClean() {
        assertTrue(Diagnostics.checkToml("").isEmpty())
        assertTrue(Diagnostics.checkToml("[tool.poetry]\nname = \"x\"\nversion = \"1\"\n").isEmpty())
        assertTrue(Diagnostics.checkToml("\n\n# just a comment\n").isEmpty())
    }

    /**
     * A PYPROJECT.TOML AS PEOPLE ACTUALLY WRITE ONE: tables, dotted keys, a multi-line array of strings, a comment after a
     * value and a URL with a `#` nowhere near a comment. Nothing here may be reported, and this is the test that would have
     * caught a key extracted from the wrong side of a quote.
     */
    @Test fun aRealPyprojectIsClean() {
        val text = """
            [build-system]
            requires = ["setuptools>=61", "wheel"]
            build-backend = "setuptools.build_meta"

            [project]
            name = "keyport"
            version = "0.29.1"   # bumped by hand
            dependencies = [
              "requests>=2.31",   # http
              "pyflakes>=3.0",
            ]
            classifiers = [
              "Programming Language :: Python :: 3",
            ]

            [project.urls]
            Homepage = "https://example.com/path?a=1"
            Source = "https://example.com/src"

            [tool.poetry.dependencies]
            python = "^3.11"
            toml = { version = "^0.10", optional = true }
        """.trimIndent()
        assertTrue(Diagnostics.checkToml(text).isEmpty())
    }

    @Test fun theCheckerIsReachedThroughTheScopeTheEditorProduces() {
        assertEquals("toml", Diagnostics.checkerFor("source.toml"))
        assertEquals("toml", Diagnostics.checkerFor("toml"))
        assertEquals(1, Diagnostics.check("a = 1\na = 2\n", "source.toml").size)
        assertEquals(0, Diagnostics.check("a = 1\n", "source.toml").size)
    }
}
