package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The word list completion offers, limited to what is visible at the caret.
 *
 * The defect: sora's identifier completion collects every word in the buffer, so a Java method offered another method's
 * locals, and the popup could not tell the user which of them were real. The repair keeps the block a person can see -
 * the innermost brace pair, the enclosing shell function, the caret's own yaml level - and falls back to the whole
 * buffer for anything it cannot decide.
 *
 * THE CONSTRAINT THESE CASES ALSO HOLD: the scoped list is a SUBSET of the buffer's words. A scope that offered a word
 * the file does not contain would be a new feature and not this one, so every case below checks the direction as well
 * as the membership.
 */
class ScopedWordsTest {

    private val java = """
        class A {
            int field;
            void one() {
                int alpha = 0;
            }
            void two() {
                int beta = 1;
            }
        }
    """.trimIndent()

    @Test fun aJavaMethodDoesNotOfferAnotherMethodsLocal() {
        // The caret is inside two()'s body, on the line with `beta`.
        val offered = ScopedWords.inScope(java, 6, 8, "source.java")
        assertTrue("the enclosing method's own local is offered", "beta" in offered)
        assertTrue("a field of the class is offered from inside a method", "field" in offered)
        assertFalse("another method's local is NOT offered", "alpha" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(java).toSet() }.isEmpty())
    }

    private val shell = """
        #!/bin/sh
        set -eu
        TOP=1
        greet() {
            local who=world
            echo who
        }
        bye() {
            local name=x
            echo name
        }
    """.trimIndent()

    @Test fun aShellFunctionDoesNotOfferAnotherFunctionsLocal() {
        val offered = ScopedWords.inScope(shell, 8, 4, "source.shell")
        assertTrue("its own local is offered", "name" in offered)
        assertTrue("a top-level variable is offered inside a function", "TOP" in offered)
        assertFalse("the other function's local is NOT offered", "who" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(shell).toSet() }.isEmpty())
    }

    private val yaml = """
        a:
          x: 1
            deep: 9
          y: 2
        b:
          z: 3
    """.trimIndent()

    @Test fun aYamlLevelOffersItsOwnKeysAndNotADeeperBlocks() {
        // The caret is on `y: 2`, at the second level.
        val offered = ScopedWords.inScope(yaml, 3, 2, "source.yaml")
        assertTrue("a sibling key is offered", "x" in offered)
        assertTrue("the key that owns this block is offered", "a" in offered)
        assertFalse("a deeper block's key is NOT offered", "deep" in offered)
        assertTrue("and the scope can only remove words", offered.toSet().let { it - ScopedWords.words(yaml).toSet() }.isEmpty())
    }

    @Test fun aScopeWithNoRuleKeepsTheWholeBuffer() {
        // THE FALLBACK IS THE OLD BEHAVIOUR ON PURPOSE. A wrong scope is worse than no scope, so a language with no rule
        // here offers exactly what it offered before this existed.
        val all = ScopedWords.words(java).toSet()
        assertEquals(all, ScopedWords.inScope(java, 6, 8, "source.python").toSet())
        assertEquals(all, ScopedWords.inScope(java, 6, 8, null).toSet())
    }
}
