package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: INSERT A HORIZONTAL RULE - `---` on its own line with exactly one blank line on each side, adding only the
 * spacing it needs so pressing twice does not grow a gap.
 */
class MdRuleTest {
    @Test fun theRuleGetsOneBlankLineOnEachSide() {
        assertEquals("a\n\n---\n\nb", MdRule.insert("ab", 1).first)
        assertEquals("---\n", MdRule.insert("", 0).first)
    }

    @Test fun existingSpacingIsNotDoubled() {
        assertEquals("a\n\n---\n\nb", MdRule.insert("a\n\nb", 3).first)
        assertEquals("a single newline above is topped up to a blank line", "a\n\n---\n\nb", MdRule.insert("a\nb", 2).first)
        assertEquals("a caret at the end of the document gets the rule below it", "a\n\nb\n\n---\n", MdRule.insert("a\n\nb", 4).first)
    }

    @Test fun theCaretLandsJustAfterTheRule() {
        val (text, at) = MdRule.insert("a\n\nb", 3)
        assertEquals("---", text.substring(at - 3, at))
    }

    @Test fun pressingTwiceDoesNotGrowAGap() {
        val once = MdRule.insert("a\nb", 2).first
        val twice = MdRule.insert(once, once.indexOf("---") + 3).first
        assertEquals("a\n\n---\n\n---\n\nb", twice)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Insert a Horizontal Rule\", \"\") { insertMarkdownRule() }"))
        assertTrue(act.contains("\"markdown.rule\" to { insertMarkdownRule() }"))
        val helper = Regex("private fun insertMarkdownRule\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val (text, caret) = MdRule.insert(ed.text.toString(), start)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"Inserted a horizontal rule\""))
    }
}
