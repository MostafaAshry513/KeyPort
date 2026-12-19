package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ClosedTabsTest {
    private fun t(name: String, text: String = "x", dirty: Boolean = false, index: Int = 0) =
        ClosedTab(null, name, text, dirty, 0, 0, index)

    @Test fun theNewestCloseComesBackFirst() {
        val s = ClosedTabs()
        s.remember(t("a")); s.remember(t("b"))
        assertEquals("b", s.takeLast()?.name)
        assertEquals("a", s.takeLast()?.name)
        assertNull(s.takeLast())
    }

    @Test fun theCapDropsTheOldestClose() {
        val s = ClosedTabs(cap = 3)
        listOf("a", "b", "c", "d").forEach { s.remember(t(it)) }
        assertEquals(3, s.size())
        assertEquals("d", s.takeLast()?.name)
        assertEquals("c", s.takeLast()?.name)
        assertEquals("b", s.takeLast()?.name)
        assertNull(s.takeLast())
    }

    @Test fun aBufferOverTheCapIsNotRemembered() {
        val s = ClosedTabs(maxChars = 8)
        assertFalse(s.remember(t("big", text = "0123456789")))
        assertEquals(0, s.size())
        assertTrue(s.remember(t("fits", text = "01234567")))
        assertEquals(1, s.size())
    }

    @Test fun aRestoreKeepsWhatTheTabCarried() {
        val s = ClosedTabs()
        s.remember(ClosedTab("content://a", "a.txt", "hello", dirty = true, caretLine = 3, caretCol = 2, index = 1, remote = "/srv/a.txt"))
        val r = s.takeLast()!!
        assertEquals("content://a", r.uri)
        assertEquals("hello", r.text)
        assertTrue(r.dirty)
        assertEquals(3, r.caretLine)
        assertEquals(2, r.caretCol)
        assertEquals(1, r.index)
        assertEquals("/srv/a.txt", r.remote)
    }
}
