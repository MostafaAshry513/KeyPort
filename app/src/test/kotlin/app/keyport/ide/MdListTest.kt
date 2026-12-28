package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: TOGGLE LIST MARKER (BULLET/NUMBER/TASK) - plain -> `- ` -> `1. ` -> `- [ ] ` -> plain, one line at a time,
 * with fenced code, blank lines and heading lines refused and every byte after the marker kept.
 */
class MdListTest {
    private fun apply(content: String, first: Int, last: Int): String {
        val edits = MdList.plan(content, first, last)
        if (edits.isEmpty()) return content
        val sb = StringBuilder(content)
        for (e in edits.asReversed()) sb.replace(e.start, e.end, e.text)
        return sb.toString()
    }

    @Test fun aPlainLineCyclesThroughTheThreeMarkersAndBack() {
        assertEquals("- item", apply("item", 0, 0))
        assertEquals("1. item", apply("- item", 0, 0))
        assertEquals("- [ ] item", apply("1. item", 0, 0))
        assertEquals("the marker and its space both go", "item", apply("- [ ] item", 0, 0))
    }

    @Test fun theRestOfTheLineAndItsIndentationAreKept() {
        assertEquals("  - item", apply("  item", 0, 0))
        assertEquals("a star bullet is a bullet, so it cycles to a number", "  1. item", apply("  * item", 0, 0))
        assertEquals("- a  `code`  line", apply("a  `code`  line", 0, 0))
        assertEquals("a task cycles to no marker; ticking is the checkbox command's job", "item", apply("- [x] item", 0, 0))
    }

    @Test fun aFencedBlockIsRefused() {
        val doc = "```\n- not a list\n```\nitem"
        assertEquals("inside the fence nothing changes", doc, apply(doc, 1, 1))
        assertEquals("after the fence it is a list again", "```\n- not a list\n```\n- item", apply(doc, 3, 3))
    }

    @Test fun aHeadingBlankLineAndSetextHeadingAreRefused() {
        assertEquals("# title", apply("# title", 0, 0))
        assertEquals("## title", apply("## title", 0, 0))
        assertEquals("", apply("", 0, 0))
        assertEquals("Title\n=====", apply("Title\n=====", 0, 0))
    }

    @Test fun aSelectionTogglesEveryLineItSpans() {
        val doc = "one\ntwo\n\n```\nx\n```"
        assertEquals("- one\n- two\n\n```\nx\n```", apply(doc, 0, 1))
        assertEquals("the blank line and the fenced line are skipped", 2, MdList.plan(doc, 0, 5).size)
    }

    @Test fun theKindIsReportedSoTheCommandCanSayIt() {
        assertEquals("bullet", MdList.plan("x", 0, 0).first().kind)
        assertEquals("number", MdList.plan("- x", 0, 0).first().kind)
        assertEquals("task", MdList.plan("1. x", 0, 0).first().kind)
        assertEquals("none", MdList.plan("- [ ] x", 0, 0).first().kind)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Toggle List Marker (bullet/number/task)\", \"\") { toggleMarkdownList() }"))
        assertTrue(act.contains("\"markdown.list\" to { toggleMarkdownList() }"))
        val helper = Regex("private fun toggleMarkdownList\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdList.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))"))
        assertTrue(helper.contains("for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"task\" -> \"Task list item\""))
        assertTrue(helper.contains("else -> \"List marker removed\""))
    }
}
