package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: SET THE AUTOSAVE DELAY - ask for the delay in milliseconds, clamp it to the range the settings page offers,
 * apply it through `changeSettings`, and say when autosave is off so the number is not mistaken for a live setting.
 */
class SetAutosaveDelayTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Set the Autosave Delay...\", \"\") { setAutosaveDelay() }"))
        assertTrue(act.contains("\"settings.autosaveDelay\" to { setAutosaveDelay() }"))
    }

    @Test fun theHandlerClampsAndGoesThroughChangeSettings() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun setAutosaveDelay\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (n == null || n < Settings.DELAY_MIN || n > Settings.DELAY_MAX)"))
        assertTrue(helper.contains("changeSettings { it.copy(autosaveDelayMs = n) }"))
        assertTrue(helper.contains("\"Use a delay from \""))
    }

    @Test fun itSaysWhenAutosaveIsOff() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun setAutosaveDelay\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the delay only bites in the AFTER_DELAY mode and the message says so",
            helper.contains("if (autosaveMode == AutosaveMode.AFTER_DELAY) \"\" else \" - autosave is off\""))
    }
}
