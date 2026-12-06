package app.keyport.ide

import org.junit.Test

/**
 * Runs [MarkdownHeadParseTest], which nothing ran before this.
 *
 * That test is an object with a main, so testDebugUnitTest never invoked it: the head/tail property was checked only
 * when someone ran it by hand. It throws AssertionError on the first failing check, so calling it here puts every
 * fixture and the 2,000 random documents in the build, and a split that stops agreeing with one pass fails the build.
 */
class MarkdownHeadParseJUnitTest {
    @Test
    fun headAndTailAgreeWithOnePass() {
        MarkdownHeadParseTest.main(emptyArray())
    }
}
