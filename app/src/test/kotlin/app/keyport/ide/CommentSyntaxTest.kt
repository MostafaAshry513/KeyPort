package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Ctrl+/ is line-comment only, so it did nothing in HTML, XML, CSS and Markdown - languages that have a comment, just
 * not a line prefix. A user pressing the one comment chord in a .html or .css file got silence and no message.
 *
 * These pin the table, and the fallback's shape: a language with a block comment is commentable, a language with
 * neither is not, and the line-comment languages keep the prefixes they had.
 */
class CommentSyntaxTest {
    @Test fun markupAndCssFallBackToTheirBlockDelimiters() {
        assertEquals("<!--" to "-->", CommentSyntax.block("text.html.basic"))
        assertEquals("<!--" to "-->", CommentSyntax.block("text.xml"))
        assertEquals("<!--" to "-->", CommentSyntax.block("text.html.markdown"))
        assertEquals("/*" to "*/", CommentSyntax.block("source.css"))
    }

    @Test fun theCFamilyAndSqlGetTheSlashStarBlock() {
        for (scope in listOf(
            "source.kotlin", "source.java", "source.js", "source.js.jsx", "source.ts", "source.tsx",
            "source.c", "source.cpp", "source.go", "source.rust", "source.sql",
        )) assertEquals(scope, "/*" to "*/", CommentSyntax.block(scope))
    }

    @Test fun aLanguageWithoutABlockCommentPointsAtTheLineChord() {
        assertEquals("This language has no block comment; Ctrl+/ comments lines", CommentSyntax.noBlockComment("source.python"))
        assertEquals("This language has no block comment; Ctrl+/ comments lines", CommentSyntax.noBlockComment("source.shell"))
        assertEquals("JSON has no comments", CommentSyntax.noBlockComment("source.json"))
        assertEquals("This file has no language, so there is no block comment to add", CommentSyntax.noBlockComment(null))
    }

    @Test fun theLineCommentLanguagesAreUnchanged() {
        assertEquals("# ", CommentSyntax.linePrefix("source.python"))
        assertEquals("# ", CommentSyntax.linePrefix("source.yaml"))
        assertEquals("// ", CommentSyntax.linePrefix("source.kotlin"))
        assertEquals("-- ", CommentSyntax.linePrefix("source.sql"))
        assertNull(CommentSyntax.linePrefix("text.html.basic"))
    }

    @Test fun jsonHasNoCommentByEitherRoute() {
        assertNull(CommentSyntax.linePrefix("source.json"))
        assertNull(CommentSyntax.block("source.json"))
    }

    @Test fun jsonWithCommentsTakesBothKindsAndPlainJsonStillTakesNone() {
        // THE PAIR IS THE ASSERTION. A .jsonc file was coloured by no grammar at all and the chord did nothing in it;
        // now it has the comments the extension is named for, and the file WITHOUT the c keeps saying JSON has none -
        // mapping the two to one scope would have given plain JSON a comment it must not have.
        assertEquals("// ", CommentSyntax.linePrefix("source.json.comments"))
        assertEquals("/*" to "*/", CommentSyntax.block("source.json.comments"))
        assertNull(CommentSyntax.linePrefix("source.json"))
        assertNull(CommentSyntax.block("source.json"))
        assertEquals("JSON has no comments", CommentSyntax.noComment("source.json"))
    }

    /**
     * THE EDGE THIS WALK FINDS IS THE PRODUCT TS OWN: CommentSyntaxTest pinned the scopes named here, and nothing asked
     * the extension table what it can produce. Mapping a new extension to a grammar with neither a line prefix nor block
     * delimiters made Ctrl+/ answer silence in it - the complaint this object was written for (HTML and CSS), in the one
     * place no test looked. The list is explicit and checked from both sides, the way the diagnostics coverage test
     * checks its checker-less scopes, so it cannot be used to hide a language that lost its comment.
     */
    @Test fun everyScopeTheExtensionTableCanProduceIsCommentableOrSaysWhyNot() {
        val noComment = setOf("source.json")
        val silent = Syntax.scopes().filter { CommentSyntax.linePrefix(it) == null && CommentSyntax.block(it) == null }
        assertEquals(
            "a scope with neither a line prefix nor block delimiters reaches Ctrl+/ as silence: add it to " +
                "CommentSyntax, or name it below with the reason it has no comment",
            emptyList<String>(),
            silent - noComment,
        )
        // The other direction: an entry on the list that in fact HAS a comment is a stale excuse, not a language fact.
        assertEquals(emptyList<String>(), noComment.filter { CommentSyntax.linePrefix(it) != null || CommentSyntax.block(it) != null })
        // And the list must name scopes the editor can actually produce, or it is a place bugs go to hide.
        assertEquals(emptySet<String>(), noComment - Syntax.scopes())
        // The one scope left says why in its own words; the generic refusal would mean the table never knew the language.
        for (scope in noComment) assertEquals("JSON has no comments", CommentSyntax.noComment(scope))
        // The walk has to be over a populated table, or it passes by asking nothing.
        assertTrue("the extension table produced ${Syntax.scopes().size} scopes", Syntax.scopes().size > 10)
    }

    /**
     * A BLANK PREFIX OR DELIMITER COMMENTS NOTHING, and it would do it silently: "//" with the space lost still works,
     * but "" or a pair whose two halves are equal produce text the language reads as code while the status line says the
     * line was commented. Nothing else in the suite asks the table for a usable answer rather than merely a present one.
     */
    @Test fun everyPrefixAndDelimiterTheTableAnswersIsUsable() {
        for (scope in Syntax.scopes()) {
            CommentSyntax.linePrefix(scope)?.let { assertTrue("$scope has a blank line prefix", it.isNotBlank()) }
            CommentSyntax.block(scope)?.let { (open, close) ->
                assertTrue("$scope's block opener is blank", open.isNotBlank())
                assertTrue("$scope's block closer is blank", close.isNotBlank())
                assertTrue("$scope's block opener and closer are the same text: $open", open != close)
            }
        }
    }

    @Test fun aLanguageWithNoCommentSaysSoInsteadOfDoingNothing() {
        // the chord returning false in silence is indistinguishable from a key that never reached the editor
        assertEquals("JSON has no comments", CommentSyntax.noComment("source.json"))
        assertEquals("This file has no language, so there is no comment to add", CommentSyntax.noComment(null))
        assertEquals("No comment syntax is known for this language", CommentSyntax.noComment("source.zzz"))
    }
}
