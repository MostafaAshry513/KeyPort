package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: CONVERT SELECTION TO A LIST - the lines are the items when there is more than one, a single line is split on
 * commas, every item is trimmed, a marker the item already carries is replaced rather than doubled, and nothing to list
 * is refused.
 */
class MdListFromTextTest {
    @Test fun aColumnBecomesABulletList() {
        assertEquals("- a\n- b\n- c", MdListFromText.of("a\nb\nc"))
        assertEquals("- a\n- b", MdListFromText.of("  a  \n\n  b  \n"))
    }

    @Test fun oneLineIsSplitOnItsCommas() {
        assertEquals("- a\n- b\n- c", MdListFromText.of("a, b, c"))
        assertEquals("- a\n- b", MdListFromText.of("a; b"))
    }

    @Test fun aMultiLineSelectionKeepsItsCommasInsideTheItem() {
        assertEquals("- a, b\n- c", MdListFromText.of("a, b\nc"))
    }

    @Test fun anExistingMarkerIsReplacedNotDoubled() {
        assertEquals("- a\n- b", MdListFromText.of("- a\n* b"))
        assertEquals("- a\n- b", MdListFromText.of("1. a\n2) b"))
        assertEquals("- a", MdListFromText.of("- a"))
    }

    @Test fun nothingToListIsRefused() {
        assertNull(MdListFromText.of(""))
        assertNull(MdListFromText.of("   \n\n  "))
        assertNull("bare markers with nothing after them are not items", MdListFromText.of("- \n- "))
        assertEquals("a marker followed by text is an item", "- , ;", MdListFromText.of("- , ; \n- "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Convert Selection to a List\", \"\") { markdownListFromSelection() }"))
        assertTrue(act.contains("\"markdown.listFromSelection\" to { markdownListFromSelection() }"))
        val helper = Regex("private fun markdownListFromSelection\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdListFromText.of("))
        assertTrue("a selection is required", helper.contains("if (!c.isSelected)"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to list is said out loud", helper.contains("No items"))
    }
}
