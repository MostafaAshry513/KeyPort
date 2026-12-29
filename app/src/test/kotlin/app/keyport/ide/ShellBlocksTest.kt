package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Shell function boundaries, and the words they decide are visible.
 *
 * THE DEFECT THIS HOLDS SHUT. The previous rule looked backwards for a line ending in `{` and forwards for a lone `}`,
 * so a nested brace group inside a function - a subshell, a brace group, a case arm's block - closed the function early
 * and everything after it counted as the script's top level. Measured on a five-function script with one brace group,
 * `deploy()`'s locals `target` and `after_group` were offered inside `other()`. Offering a word that is not in scope is
 * the direction this line of work exists to stop.
 */
class ShellBlocksTest {

    private val script = listOf(
        "#!/bin/sh",                          // 0
        "set -eu",                            // 1
        "TOP=1",                              // 2
        "deploy() {",                         // 3
        "    local target=\"\$1\"",          // 4
        "    if [ -z \"\$target\" ]; then",  // 5
        "        exit 1",                     // 6
        "    fi",                             // 7
        "    {",                              // 8
        "        echo inner",                 // 9
        "    }",                              // 10
        "    local after_group=1",            // 11
        "    echo \"\$target\"",             // 12
        "}",                                  // 13
        "other() {",                          // 14
        "    local name=x",                   // 15
        "    echo \"\$name\"",               // 16
        "}",                                  // 17
    ).joinToString("\n")

    @Test fun aNestedBraceGroupDoesNotCloseTheFunction() {
        val f = ShellBlocks.enclosingFunction(script, 11)!!
        assertEquals(3, f.open)
        assertEquals(13, f.close)
    }

    @Test fun anotherFunctionsLocalsAreNotOfferedAcrossABraceGroup() {
        val inOther = ScopedWords.inScope(script, 15, 4, "source.shell")
        assertTrue("its own local", "name" in inOther)
        assertFalse("deploy's local after its brace group must not leak", "after_group" in inOther)
        assertFalse("nor its parameter", "target" in inOther)
        assertFalse("nor a word from inside the group", "inner" in inOther)
    }

    @Test fun theScriptsTopLevelIsVisibleInsideEveryFunction() {
        assertTrue("a script-level variable", "TOP" in ScopedWords.inScope(script, 15, 4, "source.shell"))
    }

    /** At the top level the script's own lines are visible and a function's body is not, which is the same trade. */
    @Test fun atTheTopLevelAFunctionsBodyIsNotOffered() {
        val top = ScopedWords.inScope(script, 2, 0, "source.shell")
        assertTrue("a script-level variable", "TOP" in top)
        assertFalse("a function's local", "target" in top)
        assertFalse("nor another's", "name" in top)
        assertNull(ShellBlocks.enclosingFunction(script, 2))
    }

    @Test fun aBraceInAStringOrACommentIsNotABrace() {
        val tricky = listOf("f() {", "    echo '}'", "    echo \"}\"", "    # }", "    local x=1", "}").joinToString("\n")
        assertEquals(5, ShellBlocks.functions(tricky)[0].close)
        assertTrue("the body is still visible", "x" in ScopedWords.inScope(tricky, 4, 4, "source.shell"))
    }

    @Test fun aFlatFunctionStillClosesAtItsOwnBrace() {
        val flat = listOf("a() {", "    local one=1", "}", "b() {", "    local two=2", "}").joinToString("\n")
        assertEquals(2, ShellBlocks.functions(flat)[0].close)
        assertEquals(5, ShellBlocks.functions(flat)[1].close)
        assertFalse("two must not leak into a()", "two" in ScopedWords.inScope(flat, 1, 4, "source.shell"))
    }
}
