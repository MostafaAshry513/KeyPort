package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT A RULE UNDER THIS LINE - as wide as the line's visible text, `=` by default, refused for a blank line.
 */
class UnderlineTest {
    @Test fun theRuleIsAsWideAsTheVisibleText() {
        assertEquals("=====", Underline.rule("Title"))
        assertEquals("==========", Underline.rule("Some Title"))
        assertEquals("trailing spaces are not part of a title", "=====", Underline.rule("Title   "))
        assertEquals("indentation counts, it is part of the line", "=======", Underline.rule("  Title"))
    }

    @Test fun theCharacterIsTheCallers() {
        assertEquals("-----", Underline.rule("Title", '-'))
        assertEquals("*****", Underline.rule("Title", '*'))
    }

    @Test fun aBlankLineIsRefused() {
        assertNull(Underline.rule(""))
        assertNull(Underline.rule("   "))
        assertNull(Underline.rule("\t"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert a Rule Under This Line\", \"\") { insertRuleUnder() }"))
        assertTrue(act.contains("\"edit.ruleUnder\" to { insertRuleUnder() }"))
        val helper = Regex("private fun insertRuleUnder\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("Underline.rule(ed.text.getLineString(line))"))
        assertTrue(helper.contains("t.insert(line, col, \"\\n\" + rule)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"This line has nothing to underline\""))
    }
}
