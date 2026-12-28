package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: NEXT / PREVIOUS HEADING - the next or previous ATX heading line, fenced code skipped and no wrapping at
 * either end.
 */
class MdHeadingNavTest {
    private val doc = "# one\ntext\n## two\ntext\n```\n# not a heading\n```\n### three"

    @Test fun theNextHeadingIsFoundBelowTheCaret() {
        assertEquals(2, MdHeadingNav.step(doc, 0, true))
        assertEquals(7, MdHeadingNav.step(doc, 3, true))
    }

    @Test fun thePreviousHeadingIsFoundAboveTheCaret() {
        assertEquals(2, MdHeadingNav.step(doc, 7, false))
        assertEquals(0, MdHeadingNav.step(doc, 2, false))
    }

    @Test fun aHeadingInsideAFenceIsNotAHeading() {
        assertEquals("the fenced # is skipped", 7, MdHeadingNav.step(doc, 4, true))
        assertEquals("going back, the fenced # is skipped too", 2, MdHeadingNav.step(doc, 7, false))
    }

    @Test fun theEndsDoNotWrap() {
        assertNull(MdHeadingNav.step(doc, 7, true))
        assertNull(MdHeadingNav.step(doc, 0, false))
        assertNull(MdHeadingNav.step("no headings here", 0, true))
        assertNull(MdHeadingNav.step(doc, 99, true))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Next Heading\", \"\") { stepMarkdownHeading(true) }"))
        assertTrue(act.contains("Cmd(\"Markdown: Previous Heading\", \"\") { stepMarkdownHeading(false) }"))
        assertTrue(act.contains("\"markdown.nextHeading\" to { stepMarkdownHeading(true) }"))
        assertTrue(act.contains("\"markdown.prevHeading\" to { stepMarkdownHeading(false) }"))
        val helper = Regex("private fun stepMarkdownHeading\\(forward: Boolean\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdHeadingNav.step(ed.text.toString(), line, forward)"))
        assertTrue(helper.contains("ed.setSelectionRegion(target, 0, target, ed.text.getColumnCount(target))"))
        assertTrue(helper.contains("\"No heading below this one\""))
        assertTrue(helper.contains("\"No heading above this one\""))
    }
}
