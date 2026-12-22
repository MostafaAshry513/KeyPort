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

    @Test fun theLineCommentLanguagesAreUnchanged() {
        assertEquals("# ", CommentSyntax.linePrefix("source.python"))
        assertEquals("# ", CommentSyntax.linePrefix("source.yaml"))
        assertEquals("// ", CommentSyntax.linePrefix("source.kotlin"))
        assertEquals("-- ", CommentSyntax.linePrefix("source.sql"))
        assertNull(CommentSyntax.linePrefix("text.html.basic"))
    }

    @Test fun aLanguageWithEitherCommentIsCommentableAndOneWithNeitherIsNot() {
        assertTrue(CommentSyntax.canComment("text.html.basic"))
        assertTrue(CommentSyntax.canComment("source.python"))
        assertFalse(CommentSyntax.canComment("source.json"))
        assertFalse(CommentSyntax.canComment(null))
    }

    @Test fun jsonHasNoCommentByEitherRoute() {
        assertNull(CommentSyntax.linePrefix("source.json"))
        assertNull(CommentSyntax.block("source.json"))
    }
}
