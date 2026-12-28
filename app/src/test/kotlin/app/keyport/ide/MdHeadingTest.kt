package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: TOGGLE HEADING (H1/H2/H3) - the marker at column 0 is cycled from the palette: `# ` -> `## ` -> `### ` ->
 * plain -> `# `; fenced code, blank lines and setext headings are refused, and every byte after the marker is kept.
 */
class MdHeadingTest {
    private fun apply(content: String, first: Int, last: Int): String {
        val edits = MdHeading.plan(content, first, last)
        if (edits.isEmpty()) return content
        val sb = StringBuilder(content)
        for (e in edits.asReversed()) sb.replace(e.start, e.end, e.text)
        return sb.toString()
    }

    @Test fun aPlainLineBecomesH1ThenCyclesToH2AndH3ThenPlain() {
        assertEquals("# title", apply("title", 0, 0))
        assertEquals("## title", apply("# title", 0, 0))
        assertEquals("### title", apply("## title", 0, 0))
        assertEquals("the marker and its space both go", "title", apply("### title", 0, 0))
        assertEquals("a fourth press starts again", "# title", apply("title", 0, 0))
    }

    @Test fun theRestOfTheLineIsKeptByteForByte() {
        assertEquals("## a  `code`  line", apply("# a  `code`  line", 0, 0))
        assertEquals("# Title ##", apply("Title ##", 0, 0))
    }

    @Test fun theIndentationIsKeptAndTheMarkerGoesAfterIt() {
        assertEquals("  # item", apply("  item", 0, 0))
        assertEquals("  ## item", apply("  # item", 0, 0))
    }

    @Test fun aFencedBlockIsRefused() {
        val doc = "```\n# not a heading\n```\n# real"
        assertEquals("inside the fence nothing changes", doc, apply(doc, 1, 1))
        assertEquals("after the fence it is a heading again", "```\n# not a heading\n```\n## real", apply(doc, 3, 3))
    }

    @Test fun aBlankLineAndASetextHeadingAreRefused() {
        assertEquals("", apply("", 0, 0))
        assertEquals("   ", apply("   ", 0, 0))
        assertEquals("Title\n=====", apply("Title\n=====", 0, 0))
        assertEquals("Sub\n---", apply("Sub\n---", 0, 0))
    }

    @Test fun aSelectionTogglesEveryLineItSpans() {
        val doc = "one\ntwo\n\n```\nx\n```"
        assertEquals("both plain lines become H1", "# one\n# two\n\n```\nx\n```", apply(doc, 0, 1))
        val edits = MdHeading.plan(doc, 0, 5)
        assertEquals("the blank line and the fenced line are skipped", 2, edits.size)
        assertEquals(listOf(1, 1), edits.map { it.level })
    }

    @Test fun theLevelIsReportedSoTheCommandCanSayIt() {
        assertEquals(1, MdHeading.plan("x", 0, 0).first().level)
        assertEquals(2, MdHeading.plan("# x", 0, 0).first().level)
        assertEquals(0, MdHeading.plan("### x", 0, 0).first().level)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Heading (H1/H2/H3)\", \"\") { toggleMarkdownHeading() }"))
        assertTrue(act.contains("\"markdown.heading\" to { toggleMarkdownHeading() }"))
        val helper = Regex("private fun toggleMarkdownHeading\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdHeading.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))"))
        assertTrue(helper.contains("for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("say(\"markdown.heading\", if (level == 0) \"Heading removed\" else \"Heading \$level\")"))
    }
}
