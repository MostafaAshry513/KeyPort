package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: JOIN LINES WITH A SEPARATOR - items trimmed, blank lines dropped, the separator the caller's, and fewer than two
 * items refused.
 */
class JoinTextTest {
    @Test fun theLinesJoinWithTheSeparator() {
        assertEquals("a, b, c", JoinText.join("a\nb\nc", ", "))
        assertEquals("a,b,c", JoinText.join("a\nb\nc", ","))
        assertEquals("a | b", JoinText.join("a\nb", " | "))
        assertEquals("an empty separator glues them", "abc", JoinText.join("a\nb\nc", ""))
    }

    @Test fun itemsAreTrimmedAndBlankLinesDropped() {
        assertEquals("a, b", JoinText.join("  a  \n\n\tb\t\n", ", "))
        assertEquals("a, b", JoinText.join("a\r\nb\r\n", ", "))
    }

    @Test fun fewerThanTwoItemsIsRefused() {
        assertNull(JoinText.join("only", ", "))
        assertNull(JoinText.join("", ", "))
        assertNull(JoinText.join("\n\n", ", "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Join Lines with a Separator...\", \"\") { joinLinesWithSeparator() }"))
        assertTrue(act.contains("\"edit.joinWith\" to { joinLinesWithSeparator() }"))
        val helper = Regex("private fun joinLinesWithSeparator\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.joinWith\", \"Select the lines to join first\"); return }"))
        assertTrue(helper.contains("JoinText.join(ed.text.substring(c.left, c.right), sep)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"Select at least two lines to join\""))
    }
}
