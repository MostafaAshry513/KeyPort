package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: SET THE AUTOSAVE MODE - the three modes as a list with the current one marked, applied through the same
 * `setAutoSaveMode` the toggles use.
 */
class PickAutosaveModeTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Set the Autosave Mode...\", \"\") { pickAutosaveMode() }"))
        assertTrue(act.contains("\"settings.autosaveMode\" to { pickAutosaveMode() }"))
    }

    @Test fun everyModeIsListedWithTheCurrentOneMarked() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val fn = Regex("private fun pickAutosaveMode\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(fn.contains("AutosaveMode.values().toList()"))
        assertTrue("the current mode is named", fn.contains("if (m == autosaveMode) label + \"  (current)\" else label"))
        assertTrue(fn.contains("setAutoSaveMode(m)"))
        assertTrue("all three modes have a label", fn.contains("AutosaveMode.OFF -> \"Off\"") &&
            fn.contains("AutosaveMode.AFTER_DELAY -> \"After a delay (\"") &&
            fn.contains("AutosaveMode.ON_FOCUS_CHANGE -> \"When the app goes to the background\""))
    }

    @Test fun theChosenModeGoesThroughTheOneSetter() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val setter = Regex("private fun setAutoSaveMode\\(m: AutosaveMode\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(setter.contains("autosaveMode = m"))
        assertTrue(setter.contains("prefs.edit().putString(\"autosaveMode\", m.id)"))
    }
}
