package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Enter after an opening brace. The newline copies the line's own indentation and stops there, so `fun f() {` + Enter
 * put the body in the header's column and the user typed the unit by hand - on a phone that is four taps of a space bar.
 *
 * BraceIndent decides; KpEditor finds the line, reads the two characters out of the code mask and performs it. The cases
 * that answer null are the half that matters: a brace inside a string or a comment is text, and an indent added there
 * moves the caret to a column the code does not continue at.
 */
class BraceIndentTest {
    /** The caret read KpEditor performs: the last code char before the caret and the first one after it, from the mask. */
    private fun enter(line: String, caret: Int = line.length, unit: String = "    "): String? {
        val mask = BracketTools.codeMask(line, listOf("//"), true)
        var last: Char? = null
        var i = caret - 1
        while (i >= 0) { if (mask[i]) { last = line[i]; break }; i-- }
        var next: Char? = null
        i = caret
        while (i < line.length) { if (mask[i]) { next = line[i]; break }; i++ }
        return BraceIndent.afterEnter(line.takeWhile { it == ' ' || it == '\t' }, last, next, unit)
    }

    @Test fun aBlockOpenerIndentsItsBody() {
        assertEquals("fun f() { + Enter puts the body one unit in", "\n    ", enter("fun f() {"))
        assertEquals("val x = mapOf(", null, enter("val x = mapOf("))
    }

    @Test fun theIndentIsTheLinesOwnSoANestedBlockGoesDeeper() {
        assertEquals("\n        ", enter("    if (x) {"))
        assertEquals("a brace in a tab-indented file gets a tab", "\n\t\t", enter("\twhile (true) {", unit = "\t"))
        assertEquals("a two-space setting is the unit", "\n  ", enter("class A {", unit = "  "))
    }

    @Test fun aBraceInAStringOrACommentIsTextAndNotABlock() {
        assertNull("a brace that closes a string opens nothing", enter("val s = \"{\""))
        assertNull("a commented brace opens nothing", enter("// fun f() {"))
        assertNull("a brace inside a block comment opens nothing", enter("/* fun f() {"))
    }

    @Test fun theTwoLanguagesAddedTonightIndentTheirBodiesToo() {
        // A .gradle and a .php file are coloured, commentable and in the outline; without this set they were the one
        // thing a new scope has to reach that nothing named - a body typed after a Gradle closure or a PHP method
        // header began in the header's column, on a phone, where the indent is the expensive part.
        // THE SCOPE IS ASKED FIRST, because the rest of this test calls afterEnter directly and would pass with the set
        // unchanged: a test that hands itself the answer proves nothing about the table that decides.
        assertTrue("source.groovy must be a braced scope", BraceIndent.indents("source.groovy"))
        assertTrue("source.php must be a braced scope", BraceIndent.indents("source.php"))
        assertEquals("\n    ", enter("task clean(type: Delete) {"))
        assertEquals("\n    ", enter("dependencies {"))
        assertEquals("\n        ", enter("    public function name(): string {"))
        assertEquals("the closer keeps the header's column", "\n    \n", enter("class Route {}", caret = 13))
    }

    @Test fun enterBetweenBracesOpensTheBodyAndClosesIt() {
        assertEquals("the closer keeps the header's column", "\n    \n", enter("fun f() {}", caret = 9))
        assertEquals("a nested pair", "\n        \n    ", enter("    if (x) {}", caret = 12))
    }

    @Test fun onlyTheBracedLanguagesIndent() {
        for (s in listOf("source.kotlin", "source.java", "source.js", "source.ts", "source.go", "source.rust", "source.json", "source.json.comments", "source.css", "source.groovy", "source.php", "source.css.scss", "source.css.less")) {
            assertTrue("$s opens a block with a brace", BraceIndent.indents(s))
        }
        for (s in listOf("source.python", "source.shell", "source.ruby", "source.yaml", "source.toml", "source.sql", "source.dockerfile", null)) {
            assertFalse("$s does not", BraceIndent.indents(s))
        }
    }
}
