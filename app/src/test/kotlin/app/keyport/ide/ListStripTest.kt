package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: REMOVE THE LIST MARKERS - the bullet or number goes, the indentation stays, a line with no marker is untouched,
 * and nothing stripped is refused.
 */
class ListStripTest {
    @Test fun theBulletsGo() {
        assertEquals("one\ntwo", ListStrip.strip("- one\n- two"))
        assertEquals("one\ntwo", ListStrip.strip("* one\n+ two"))
    }

    @Test fun theNumbersGo() {
        assertEquals("one\ntwo", ListStrip.strip("1. one\n2) two"))
        assertEquals("one", ListStrip.strip("12. one"))
    }

    @Test fun theIndentationStays() {
        assertEquals("  one\n    two", ListStrip.strip("  - one\n    - two"))
        assertEquals("\tone", ListStrip.strip("\t- one"))
    }

    @Test fun aLineWithNoMarkerIsUntouched() {
        assertEquals("a paragraph\none", ListStrip.strip("a paragraph\n- one"))
        assertEquals("well-known", ListStrip.strip("well-known").let { it ?: "well-known" })
        assertNull("no marker anywhere", ListStrip.strip("well-known\n3.5 kg"))
    }

    @Test fun aBlankLineIsLeftAlone() {
        assertEquals("one\n\ntwo", ListStrip.strip("- one\n\n- two"))
    }

    @Test fun aTaskBoxIsPartOfTheMarker() {
        assertEquals("the box is a property of the list, not of the text", "item", ListStrip.strip("- [ ] item"))
        assertEquals("item", ListStrip.strip("- [x] item"))
        assertEquals("item", ListStrip.strip("1. [X] item"))
        assertEquals("  item", ListStrip.strip("  - [ ] item"))
        assertEquals("a line that is only a box leaves an empty line", "", ListStrip.strip("- [ ]"))
    }

    @Test fun nothingToStripIsRefused() {
        assertNull(ListStrip.strip(""))
        assertNull(ListStrip.strip("plain text"))
        assertNull(ListStrip.strip("   "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove the List Markers\", id = \"edit.stripListMarkers\", \"\") { stripListMarkers() }"))
        assertTrue(act.contains("\"edit.stripListMarkers\" to { stripListMarkers() }"))
        val helper = Regex("private fun stripListMarkers\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ListStrip.strip("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing stripped is said out loud", helper.contains("No list markers"))
    }
}
