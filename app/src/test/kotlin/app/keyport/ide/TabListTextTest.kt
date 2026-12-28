package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE: COPY THE OPEN TABS - one tab per line with a leading dirty marker and the path when there is one; an untitled tab
 * gets its name alone rather than a dangling separator, and no tabs is refused.
 */
class TabListTextTest {
    @Test fun theListCarriesNameMarkerAndPath() {
        val text = TabListText.format(
            listOf(
                TabListText.Tab("a.py", "/sdcard/kpproj/a.py", true),
                TabListText.Tab("b.md", "/sdcard/kpproj/b.md", false),
            ),
        )!!
        assertEquals("* a.py  /sdcard/kpproj/a.py\n  b.md  /sdcard/kpproj/b.md", text)
    }

    @Test fun anUntitledTabHasNoDanglingSeparator() {
        assertEquals("  untitled.txt", TabListText.format(listOf(TabListText.Tab("untitled.txt", null, false))))
        assertEquals("  a.py", TabListText.format(listOf(TabListText.Tab("a.py", "a.py", false))))
    }

    @Test fun noTabsIsRefused() {
        assertNull(TabListText.format(emptyList()))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Copy the Open Tabs\", \"\") { copyOpenTabs() }"))
        assertTrue(act.contains("\"file.copyTabs\" to { copyOpenTabs() }"))
        val helper = Regex("private fun copyOpenTabs\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("TabListText.format(tabs)"))
        assertTrue(helper.contains("setClipboard(text)"))
        assertTrue(helper.contains("\"No tabs are open\""))
    }
}
