package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/**
 * R13 breadcrumb: the symbol path shown in the status line for the caret's line. The device row in
 * `tools/qa/breadcrumb_rows.sh` asserts the same strings through the accessibility tree; this is the
 * logic side, including the case the row uses as its control (no outline, so no breadcrumb).
 */
class BreadcrumbTest {

    private val nested = listOf(
        "# Alpha", "", "intro text", "", "## Beta", "", "beta body", "",
        "### Gamma", "", "gamma body", "", "## Delta", "", "delta body", "",
    ).joinToString("\n")

    private fun label(text: String, line: Int, name: String = "nested.md") =
        Breadcrumb.label(SymbolOutline.extract(text, name), line)

    @Test fun namesTheEnclosingHeadings() {
        assertEquals("Alpha", label(nested, 0))
        assertEquals("Alpha", label(nested, 2))
        assertEquals("Alpha > Beta", label(nested, 4))
        assertEquals("Alpha > Beta", label(nested, 6))
        assertEquals("Alpha > Beta > Gamma", label(nested, 10))
        assertEquals("Alpha > Delta", label(nested, 14))
    }

    @Test fun noOutlineMeansNoCrumbs() {
        val plain = "just a paragraph\n\nanother one\n"
        assertEquals(0, SymbolOutline.extract(plain, "plain.md").size)
        assertEquals("", label(plain, 0))
        assertEquals("", label(plain, 1))
        assertEquals("", Breadcrumb.label(emptyList(), 5))
    }

    @Test fun caretBeforeTheFirstHeadingHasNoCrumb() {
        val doc = "intro\n\n# Alpha\n\ntext\n"
        assertEquals("", label(doc, 0))
        assertEquals("Alpha", label(doc, 4))
    }

    @Test fun fencedHeadingsAreNotHeadings() {
        val doc = "# A\n\n```\n# not a heading\n```\n\n## B\n"
        assertEquals(listOf("A", "B"), SymbolOutline.extract(doc, "f.md").map { it.name })
        assertEquals("A > B", label(doc, 6, "f.md"))
    }

    @Test fun aSkippedLevelStillBuildsAPath() {
        val doc = "# A\n\n### C\n\ntext\n"
        assertEquals("A > C", label(doc, 3))
    }

    @Test fun pathIsOutermostFirst() {
        val p = Breadcrumb.path(SymbolOutline.extract(nested, "nested.md"), 10)
        assertEquals(listOf("Alpha", "Beta", "Gamma"), p.map { it.name })
        assertEquals(listOf(0, 1, 2), p.map { it.level })
    }

    @Test fun longPathsAreTruncatedFromTheLeft() {
        val long = label(nested, 10)
        assertEquals("Alpha > Beta > Gamma", long)
        val cut = Breadcrumb.label(SymbolOutline.extract(nested, "nested.md"), 10, max = 12)
        assertEquals(12, cut.length)
        assertTrue(cut.startsWith("..."))
        assertTrue(cut.endsWith("Gamma"))
    }

    @Test fun otherLanguagesStillProduceAPath() {
        val py = "class A:\n    def one(self):\n        pass\n"
        assertEquals("A > one", label(py, 2, "a.py"))
    }
}
