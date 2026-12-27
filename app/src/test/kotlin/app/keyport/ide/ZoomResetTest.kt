package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * VIEW: RESET ZOOM - the way back from persisted zoom in/out on a phone.
 *
 * The reset is not a second copy of the zoom logic: it calls the same zoom() path with the delta to the Settings
 * default, so the split editors, every terminal, the live state and the saved font pref all agree exactly as after a
 * Zoom In/Out. The status toast names the resulting size.
 */
class ZoomResetTest {
    @Test fun theDefaultFontSizeIsTheOneResetReturnsTo() {
        assertEquals(14f, Settings().fontSize, 0f)
    }

    @Test fun thePaletteRowAndBindableIdReachTheSharedZoomPath() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"View: Reset Zoom\", \"\") { resetZoom() }"))
        assertTrue(act.contains("\"view.zoomReset\" to { resetZoom() }"))
        val helper = Regex("private fun resetZoom\\(\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("goes through zoom(), not a second assignment path", helper.contains("zoom(Settings().fontSize - fontSize)"))
        assertTrue("names the resulting size", helper.contains("toast(\"Zoom reset to \${fontSize.toInt()} sp\")"))
    }

    @Test fun zoomStillUpdatesEditorsTerminalsAndTheSavedFont() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val zoom = Regex("private fun zoom\\(d: Float\\) \\{([\\s\\S]{0,600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(zoom.contains("listOf(ed1, ed2).forEach { it?.setTextSize(fontSize) }"))
        assertTrue(zoom.contains("terms.forEach { it.setTextSize(LocalShell.sizeSp(fontSize)) }"))
        assertTrue(zoom.contains("prefs.edit().putFloat(\"font\", fontSize).apply()"))
    }
}
