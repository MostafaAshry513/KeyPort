package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/**
 * Language knowledge is spread across seven conversion functions today (Syntax.scopeFor, EditOps.commentPrefix,
 * SnippetEngine.languageForFile, SnippetEngine.lineComment, SymbolOutline.languageFor, RemoteLangs.forScope,
 * RemoteLangs.languageId) with no single source of truth. These cases do not test any one of them; they test that
 * the functions agree with each other for the same file, which is the property that has no check at all.
 */
class LanguageConsistencyTest {
    @Test fun rubyIsCommentedWithHashByBothTables() {
        assertEquals("#", SnippetEngine.lineComment("a.rb"))
        assertEquals("# ", EditOps.commentPrefix("source.ruby"))
    }

    @Test fun dockerfileIsCommentedWithHashByBothTables() {
        assertEquals("#", SnippetEngine.lineComment("Dockerfile"))
        assertEquals("# ", EditOps.commentPrefix("source.dockerfile"))
    }

    @Test fun languagesWithNoLineCommentAreNotGivenSlashSlash() {
        for (f in listOf("a.html", "a.css", "a.xml", "a.md", "a.json")) {
            assertNotEquals("$f must not be commented with //", "//", SnippetEngine.lineComment(f))
        }
    }

    /** A bracket inside a comment is not code: the mask that decides must know the language's comment token. */
    @Test fun aBracketInsideAPythonCommentIsNotCode() {
        val text = "f(\n# )\n"
        val py = BracketTools.codeMask(text, listOf("#"), false)
        assertEquals(null, BracketTools.findMatch(text, 1, py))
        // The default mask knows only "//", so the same file reads as an unclosed bracket with a match in a comment.
        assertNotEquals(null, BracketTools.findMatch(text, 1, BracketTools.codeMask(text)))
    }
}
