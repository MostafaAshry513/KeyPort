package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The three renderer suites are plain `main()` programs, and until now nothing in the build ran them: `gradle test`
 * found three classes with no runnable methods and reported InvalidTestClassError for each, so the tests that cover
 * the parser, the pane's model and the differential against the pre-memo renderer never executed anywhere. A green
 * markdown suite was green partly because these were absent.
 *
 * Each suite now returns its failure count instead of calling System.exit, which would take the test JVM down with it,
 * and these three tests assert the count is zero. The suites still run standalone through their own main().
 */
class RendererSuitesTest {

    @Test
    fun rendererSuite() {
        assertEquals("MarkdownRendererSuite failures", 0, MarkdownRendererSuite.runAll())
    }

    @Test
    fun previewSuite() {
        assertEquals("MdPreviewSuite failures", 0, MdPreviewSuite.runAll())
    }

    @Test
    fun memoDiffSuite() {
        assertEquals("MarkdownMemoDiffSuite failures", 0, MarkdownMemoDiffSuite.runAll())
    }
}
