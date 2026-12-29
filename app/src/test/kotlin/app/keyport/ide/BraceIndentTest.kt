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

    /**
     * EVERY SCOPE THE EDITOR CAN OPEN INDENTS ON A BRACE, OR SAYS WHY IT DOES NOT.
     *
     * This set has already been missed once: Groovy and PHP shipped coloured, commentable, in the status line and in
     * the outline, with no indent after `{` - because a language has to reach four tables and only three of them had a
     * test that would notice. The comment above SCOPES names the languages that are out on purpose; this makes that
     * naming a mechanism, so a brace language added in six months reds here instead of shipping a body in its header's
     * column.
     */
    @Test fun everyScopeTheEditorCanOpenIndentsOnABraceOrSaysWhyItDoesNot() {
        // Each of these has blocks that are not braces: Python's indentation, shell's if/then/fi, Ruby's end, Lua's
        // then/do/end, YAML and TOML's structure, SQL's BEGIN/END, a Dockerfile's instructions, a recipe line, an
        // ignore pattern, and the markup languages, where an indent after `{` would be moving a caret in data rather
        // than in code.
        val noBrace = setOf(
            "source.python", "source.shell", "source.ruby", "source.lua", "source.yaml", "source.toml", "source.sql",
            "source.dockerfile", "source.makefile", "source.ignore",
            "text.html.basic", "text.xml", "text.html.markdown",
            // THE TWO OF THE SIX THAT ARE NOT BRACED LANGUAGES: a `{` in a .tex file is an argument (`\command{x}`)
            // and a `{` in a diff is the text of a changed line, so indenting a body after either moves a caret in
            // content rather than in a block.
            "text.tex.latex", "source.diff",
        )
        val reachable = Syntax.scopes() + ConfigNames.scopes()
        val missing = reachable.filter { !BraceIndent.indents(it) && it !in noBrace }
        assertEquals("these scopes can be opened and neither indent on a brace nor say why not: " +
            missing.joinToString(", "), emptyList<String>(), missing)
        // AND THE LIST IS EXACTLY THE SCOPES THAT DO NOT, so it cannot be used to hide a language that should indent.
        assertEquals("the no-brace list and the scopes that do not indent disagree",
            noBrace, reachable - BraceIndent.scopes())
        // The set may not name a scope no file can reach, or a deleted language can hide in it.
        assertEquals("these scopes are indented on a brace and no file can reach them: " +
            (BraceIndent.scopes() - reachable).joinToString(", "), emptySet<String>(), BraceIndent.scopes() - reachable)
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
