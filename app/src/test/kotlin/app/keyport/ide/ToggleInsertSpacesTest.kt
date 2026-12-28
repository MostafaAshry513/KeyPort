package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: TOGGLE INSERT SPACES - what the Tab key inserts, through `changeSettings` so the same path the settings page
 * uses runs and `IndentStyle.insertSpaces` is what changed.
 */
class ToggleInsertSpacesTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Toggle Insert Spaces (Tab Key)\", \"\") { toggleInsertSpaces() }"))
        assertTrue(act.contains("\"settings.toggleInsertSpaces\" to { toggleInsertSpaces() }"))
    }

    @Test fun theHandlerFlipsTheFlagThroughChangeSettings() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun toggleInsertSpaces\\(\\) \\{([\\s\\S]{0,600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val next = !IndentStyle.insertSpaces"))
        assertTrue(helper.contains("changeSettings { it.copy(insertSpaces = next) }"))
        assertTrue(helper.contains("\"Tab inserts spaces (\""))
        assertTrue(helper.contains("\"Tab inserts a tab character\""))
    }

    @Test fun theSettingReachesTheIndentStyle() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("applySettings puts insertSpaces into the indent style", act.contains("IndentStyle.insertSpaces = s.insertSpaces"))
    }
}
