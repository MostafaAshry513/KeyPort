package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A project's own snippet pack.
 *
 * The shapes here are the ones a real `.snippets` file has: a string body, an array body, an entry with no prefix, two
 * entries claiming one prefix, and the escapes a snippet body is full of (`$1`, `${1:default}`, `\n`). The rule under
 * test throughout is that nothing disappears without being named.
 */
class SnippetPackFileTest {

    @Test fun aStringBodyBecomesASnippet() {
        val r = SnippetPackFile.parse(
            """{ "Guard": { "prefix": "guard", "body": "if (!${'$'}1) return", "description": "early return" } }"""
        )
        assertNull(r.error)
        assertEquals(1, r.snippets.size)
        val s = r.snippets[0]
        assertEquals("guard", s.prefix)
        assertEquals("Guard", s.name)
        assertEquals("if (!\$1) return", s.body)
        assertEquals("early return", s.description)
        assertTrue(r.skipped.isEmpty())
    }

    @Test fun anArrayBodyBecomesLinesJoinedByNewline() {
        val r = SnippetPackFile.parse(
            """{ "Log": { "prefix": "log", "body": ["console.log(${'$'}1);", "${'$'}0"] } }"""
        )
        assertEquals(1, r.snippets.size)
        assertEquals("console.log(\$1);\n\$0", r.snippets[0].body)
    }

    @Test fun anEntryWithNoPrefixIsSkippedAndNamed() {
        val r = SnippetPackFile.parse(
            """{ "Nameless": { "body": "text" }, "Good": { "prefix": "g", "body": "b" } }"""
        )
        assertEquals(1, r.snippets.size)
        assertEquals("g", r.snippets[0].prefix)
        assertEquals(1, r.skipped.size)
        assertTrue(r.skipped[0].contains("Nameless"))
        assertTrue(r.skipped[0].contains("no prefix"))
    }

    @Test fun aDuplicatePrefixKeepsTheFirstAndNamesTheLater() {
        // FIRST WINS, because that is the order the file's author reads it in. The loser is named, not dropped.
        val r = SnippetPackFile.parse(
            """{ "First": { "prefix": "x", "body": "one" }, "Second": { "prefix": "x", "body": "two" } }"""
        )
        assertEquals(1, r.snippets.size)
        assertEquals("First", r.snippets[0].name)
        assertEquals("one", r.snippets[0].body)
        assertEquals(1, r.skipped.size)
        assertTrue(r.skipped[0].contains("Second"))
        assertTrue(r.skipped[0].contains("already taken"))
    }

    @Test fun aPrefixArrayUsesTheFirstAndNamesTheRest() {
        val r = SnippetPackFile.parse(
            """{ "Multi": { "prefix": ["a", "b"], "body": "body" } }"""
        )
        assertEquals(1, r.snippets.size)
        assertEquals("a", r.snippets[0].prefix)
        assertEquals(1, r.skipped.size)
        assertTrue(r.skipped[0].contains("b"))
    }

    @Test fun anEntryWithNoBodyIsSkippedAndNamed() {
        val r = SnippetPackFile.parse("""{ "Empty": { "prefix": "e" } }""")
        assertTrue(r.snippets.isEmpty())
        assertEquals(1, r.skipped.size)
        assertTrue(r.skipped[0].contains("no body"))
    }

    @Test fun aFileThatIsNotJsonIsAnErrorRatherThanAnEmptyPack() {
        // The failure this file exists to avoid: an empty pack and an unreadable file must not look the same.
        val r = SnippetPackFile.parse("{ \"A\": { \"prefix\": \"a\", ")
        assertEquals(0, r.snippets.size)
        assertTrue("an unreadable file must say so", r.error != null)
    }

    @Test fun aTopLevelArrayIsAnError() {
        val r = SnippetPackFile.parse("""[1, 2, 3]""")
        assertTrue(r.snippets.isEmpty())
        assertTrue(r.error != null)
    }

    @Test fun aBlankFileIsAnEmptyPackAndNotAnError() {
        val r = SnippetPackFile.parse("   \n\n")
        assertTrue(r.snippets.isEmpty())
        assertTrue(r.skipped.isEmpty())
        assertNull("a project may create the file before filling it", r.error)
    }

    @Test fun escapesInABodySurvive() {
        val r = SnippetPackFile.parse(
            """{ "Esc": { "prefix": "e", "body": "line1\nline2\ttab \"quoted\" \\ back" } }"""
        )
        assertEquals(1, r.snippets.size)
        assertEquals("line1\nline2\ttab \"quoted\" \\ back", r.snippets[0].body)
    }

    @Test fun thePackIsReadInFileOrder() {
        val r = SnippetPackFile.parse(
            """{ "Z": { "prefix": "z", "body": "1" }, "A": { "prefix": "a", "body": "2" } }"""
        )
        assertEquals(listOf("z", "a"), r.snippets.map { it.prefix })
    }
}
