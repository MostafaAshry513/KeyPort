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

    @Test fun aLanguageWithNoCommentSaysSoInsteadOfDoingNothing() {
        // the chord returning false in silence is indistinguishable from a key that never reached the editor
        assertEquals("JSON has no comments", CommentSyntax.noComment("source.json"))
        assertEquals("This file has no language, so there is no comment to add", CommentSyntax.noComment(null))
        assertEquals("No comment syntax is known for this language", CommentSyntax.noComment("source.zzz"))
    }
}
