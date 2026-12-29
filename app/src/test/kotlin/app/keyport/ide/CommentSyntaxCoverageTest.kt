package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * EVERY SCOPE THE EDITOR CAN OPEN ANSWERS THE COMMENT CHORD, OR SAYS WHY IT HAS NO COMMENT.
 *
 * The bug this closes is a drift, not a wrong answer. The scopes the editor can open live in three tables - Syntax's
 * extension map, Syntax's config-extension map, and ConfigNames' name rules - and the comments they take lived in two
 * `when`s in CommentSyntax that nothing could enumerate. So a grammar added to the extension map without a comment
 * entry was coloured, named in the status line, and answered "No comment syntax is known for this language" when the
 * user pressed the one comment chord in the file. Nothing failed; the two tables simply disagreed.
 *
 * THE DIRECTION THAT MATTERS IS THE FORWARD ONE. Walking the reachable scopes means a grammar added in six months
 * cannot land without either an entry or a line in the no-comment list below with the words the app says. The
 * backwards walk keeps the list honest in the other direction: a scope parked in the comment table that the editor can
 * never produce is either a dead entry or a missing extension, and both are worth failing on. This is the same shape
 * DiagnosticsDispatchTest uses for the checker table, for the same reason.
 */
class CommentSyntaxCoverageTest {

    /** The scopes the editor can hand a file: the extension tables and the name rules, and nothing written here. */
    private fun reachable(): Set<String> = Syntax.scopes() + ConfigNames.scopes()

    /**
     * Languages with no comment at all, and the words the app says in them. Being on this list is not a pass by
     * default: the second test requires the list to be exactly the reachable scopes that have no comment, so a
     * language that gains one has to leave it, and a language added without a comment has to arrive here with words.
     */
    private val NO_COMMENT = mapOf(
        "source.json" to "JSON has no comments",
        // A DIFF HAS NO COMMENT: every line is a change, `---`/`+++` are the file headers of the format itself, and a
        // `# ` inserted into a patch body would corrupt it rather than comment it.
        "source.diff" to "a diff has no comment syntax; every line in it is a change",
    )

    /**
     * Scopes in the comment table that no file can reach. EMPTY NOW, AND IT STAYS AS A PLACE TO NAME THE NEXT ONE:
     * source.lua was the only entry and it was here because no Lua grammar shipped - the grammar is vendored now, .lua
     * maps to source.lua, and the entry is live. A scope that becomes unreachable again has somewhere to say so, and
     * the walk below fails either way rather than letting a dead entry look live.
     */
    private val UNREACHABLE = emptyMap<String, String>()

    @Test fun everyScopeTheEditorCanOpenAnswersTheCommentChord() {
        val unanswered = reachable().filter {
            CommentSyntax.linePrefix(it) == null && CommentSyntax.block(it) == null && it !in NO_COMMENT
        }
        assertEquals("these scopes can be opened and have no comment and no reason: " +
            unanswered.joinToString(", "), emptyList<String>(), unanswered)
    }

    @Test fun theNoCommentListIsExactlyTheScopesThatHaveNoComment() {
        val actual = reachable().filter { CommentSyntax.linePrefix(it) == null && CommentSyntax.block(it) == null }
        assertEquals("the no-comment list and the scopes with no comment disagree",
            NO_COMMENT.keys.toSet(), actual.toSet())
        // AND THE WORDS ARE THE APP'S OWN. A scope on the list whose message says something else would be a second
        // answer to the same question, which is how the first drift started.
        for ((scope, words) in NO_COMMENT) assertEquals(scope, words, CommentSyntax.noComment(scope))
    }

    @Test fun everyScopeInTheCommentTableIsOneTheEditorCanOpen() {
        val orphans = CommentSyntax.knownScopes() - reachable() - UNREACHABLE.keys
        assertEquals("these scopes are in the comment table and no file can reach them: " +
            orphans.joinToString(", "), emptySet<String>(), orphans)
        // The unreachable list may only name scopes the table really has, or it is a place a deleted entry can hide.
        assertEquals(emptySet<String>(), UNREACHABLE.keys - CommentSyntax.knownScopes())
    }
}
