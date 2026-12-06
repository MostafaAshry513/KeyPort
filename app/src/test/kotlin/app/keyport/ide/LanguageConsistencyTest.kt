package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotEquals
import org.junit.Test

/**
 * Language knowledge is spread across seven conversion functions today (Syntax.scopeFor, EditOps.commentPrefix,
 * SnippetEngine.languageForFile, SnippetEngine.lineComment, SymbolOutline.languageFor, RemoteLangs.forScope,
 * RemoteLangs.languageId) with no single source of truth. These cases do not test any one of them; they test that
 * the functions agree with each other for the same file, which is the property that has no check at all.
 */
class LanguageConsistencyTest {
    /**
     * Ruby was the case that looked like "one table right, one wrong". It is neither: no ruby grammar ships in
     * assets/textmate, so there is no spec, and the honest answer from both consumers is "no comment token".
     * SnippetEngine's "#" was a guess by extension for a language the app cannot even highlight.
     */
    @Test fun anUnsupportedLanguageGetsNoCommentTokenFromEitherConsumer() {
        assertNull(Languages.forFile("a.rb"))
        assertEquals("", SnippetEngine.lineComment("a.rb"))
        assertNull(EditOps.commentPrefix("source.ruby"))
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

    /** Every scope a language server is registered for must be a scope the app actually has a grammar for. */
    @Test fun remoteServersOnlyNameRealScopes() {
        for (l in RemoteLangs.all) for (sc in l.scopes) {
            assertNotNull("$sc is not a scope in the language table", Languages.forScope(sc))
        }
    }

    /** Ctrl+Shift+\\ in a python file must not jump to a bracket that sits inside a "#" comment. */
    @Test fun jumpTargetInAPythonFileIgnoresACommentedBracket() {
        val text = "f(\n# )\n"
        assertNull(BracketTools.jumpTarget(text, 1, Languages.forScope("source.python")))
        assertNotNull(BracketTools.jumpTarget(text, 1, Languages.forScope("source.kotlin")))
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
