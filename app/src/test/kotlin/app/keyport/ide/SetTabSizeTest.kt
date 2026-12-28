package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: SET THE TAB SIZE - ask for a width in columns and apply it through `changeSettings`, the same path the
 * settings page uses, clamped to the range that page offers.
 */
class SetTabSizeTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Set the Tab Size...\", \"\") { setTabSize() }"))
        assertTrue(act.contains("\"settings.tabSize\" to { setTabSize() }"))
    }

    @Test fun theHandlerClampsAndGoesThroughChangeSettings() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun setTabSize\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (n == null || n < Settings.TAB_MIN || n > Settings.TAB_MAX)"))
        assertTrue(helper.contains("changeSettings { it.copy(tabSize = n) }"))
        assertTrue(helper.contains("\"Use a size from \""))
    }

    @Test fun theSettingReachesTheIndentUnit() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("applySettings puts tabSize into the indent style", act.contains("IndentStyle.tabSize = s.tabSize"))
    }
}
