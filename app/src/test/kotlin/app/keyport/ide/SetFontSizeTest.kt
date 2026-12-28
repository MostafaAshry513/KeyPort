package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * VIEW: SET THE FONT SIZE - ask for a size in sp and apply it through the same path Zoom In/Out use, clamped to the
 * range the settings page offers.
 */
class SetFontSizeTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"View: Set the Font Size...\", \"\") { setFontSize() }"))
        assertTrue(act.contains("\"view.fontSize\" to { setFontSize() }"))
    }

    @Test fun theHandlerClampsAndAppliesThroughTheZoomPath() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun setFontSize\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (v == null || v < Settings.FONT_MIN || v > Settings.FONT_MAX)"))
        assertTrue(helper.contains("fontSize = v"))
        assertTrue(helper.contains("listOf(ed1, ed2).forEach { it?.setTextSize(fontSize) }"))
        assertTrue(helper.contains("terms.forEach { it.setTextSize(LocalShell.sizeSp(fontSize)) }"))
        assertTrue(helper.contains("prefs.edit().putFloat(\"font\", fontSize).apply()"))
        assertTrue(helper.contains("\"Use a size from \""))
    }
}
