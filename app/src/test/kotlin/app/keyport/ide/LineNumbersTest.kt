package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: NUMBER THE SELECTED LINES - `1. `, `2. ` ... in front of every non-blank line, indentation kept, an existing
 * number replaced rather than doubled, fenced code skipped, and running it twice giving the same answer as once.
 */
class LineNumbersTest {
    private fun apply(content: String, first: Int, last: Int): String {
        val plan = LineNumbers.plan(content, first, last)
        if (plan.edits.isEmpty()) return content
        val sb = StringBuilder(content)
        for (e in plan.edits.asReversed()) sb.replace(e.start, e.end, e.text)
        return sb.toString()
    }

    @Test fun everyNonBlankLineGetsItsNumber() {
        assertEquals("1. a\n2. b\n3. c", apply("a\nb\nc", 0, 2))
        assertEquals("1. a\n\n2. b", apply("a\n\nb", 0, 2))
    }

    @Test fun theIndentationIsKeptAndAnExistingNumberIsReplaced() {
        assertEquals("  1. a\n  2. b", apply("  a\n  b", 0, 1))
        assertEquals("1. a\n2. b", apply("7. a\n9) b", 0, 1))
        assertEquals("running it twice is the same as once", "1. a\n2. b", apply(apply("a\nb", 0, 1), 0, 1))
    }

    @Test fun fencedCodeIsSkippedAndDoesNotConsumeANumber() {
        val doc = "a\n```\ncode\n```\nb"
        assertEquals("1. a\n```\ncode\n```\n2. b", apply(doc, 0, 4))
    }

    @Test fun theCountIsReported() {
        assertEquals(2, LineNumbers.plan("a\n\nb", 0, 2).count)
        assertEquals(0, LineNumbers.plan("\n\n", 0, 1).count)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Number the Selected Lines\", \"\") { numberSelectedLines() }"))
        assertTrue(act.contains("\"edit.numberLines\" to { numberSelectedLines() }"))
        val helper = Regex("private fun numberSelectedLines\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("LineNumbers.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))"))
        assertTrue(helper.contains("for (e in plan.edits.asReversed()) t.replace(e.start, e.end, e.text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No line here to number\""))
    }
}
