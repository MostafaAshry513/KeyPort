package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * What an editor does with a project's pack: offer the snippets, and say what the file's author would otherwise have to
 * guess.
 *
 * The three shapes are the point - no file, a clean pack, a pack with a problem - and the middle one must be silent
 * while the third must not be.
 */
class SnippetPackLoadTest {

    @Test fun noFileIsSilentAndNotAProblem() {
        val r = SnippetPackLoad.fromText(null)
        assertTrue(r.snippets.isEmpty())
        assertTrue(r.notes.isEmpty())
        assertFalse(r.present)
    }

    @Test fun aCleanPackIsSilent() {
        val r = SnippetPackLoad.fromText("""{ "Log": { "prefix": "log", "body": "console.log(${'$'}1)" } }""")
        assertEquals(1, r.snippets.size)
        assertEquals("log", r.snippets[0].prefix)
        assertTrue("a clean pack must not nag", r.notes.isEmpty())
        assertTrue(r.present)
    }

    @Test fun anUnreadableFileSaysSoInOneSentence() {
        val r = SnippetPackLoad.fromText("{ \"A\": { \"prefix\": ")
        assertTrue(r.snippets.isEmpty())
        assertEquals(1, r.notes.size)
        assertTrue(r.notes[0].contains(SnippetPackLoad.RELATIVE))
        assertTrue(r.notes[0].contains("could not be read"))
    }

    @Test fun skippedEntriesAreNamedSoTheAuthorCanFixThem() {
        val r = SnippetPackLoad.fromText(
            """{ "Nameless": { "body": "x" }, "Good": { "prefix": "g", "body": "y" } }"""
        )
        assertEquals(1, r.snippets.size)
        assertEquals(1, r.notes.size)
        assertTrue(r.notes[0].contains("1 entry was skipped"))
        assertTrue("the entry must be named, not counted", r.notes[0].contains("Nameless"))
    }

    @Test fun theCountIsPluralWhenItShouldBe() {
        val r = SnippetPackLoad.fromText(
            """{ "A": { "body": "x" }, "B": { "body": "y" }, "C": { "prefix": "c", "body": "z" } }"""
        )
        assertEquals(1, r.snippets.size)
        assertTrue(r.notes[0].contains("2 entries were skipped"))
    }

    @Test fun aBlankFileIsPresentButEmpty() {
        // A project that created the file and has not filled it in yet: nothing to offer, nothing to complain about.
        val r = SnippetPackLoad.fromText("\n\n")
        assertTrue(r.snippets.isEmpty())
        assertTrue(r.notes.isEmpty())
        assertTrue(r.present)
    }
}
