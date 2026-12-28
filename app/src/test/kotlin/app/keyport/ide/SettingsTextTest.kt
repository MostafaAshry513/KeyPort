package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: COPY THE CURRENT SETTINGS AS TEXT - the effective values, one `key: value` per line, in the names
 * settings.json uses, with a whole-number font size written as a whole number.
 */
class SettingsTextTest {
    @Test fun theValuesAreTheOnesSettingsJsonUses() {
        val text = SettingsText.format(Settings())
        assertTrue(text.contains("fontSize: 14"))
        assertTrue(text.contains("tabSize: 4"))
        assertTrue(text.contains("insertSpaces: true"))
        assertTrue(text.contains("theme: darcula"))
        assertTrue(text.contains("wordWrap: false"))
        assertTrue(text.contains("autosave: off"))
        assertTrue(text.contains("autosaveDelayMs: 1000"))
        assertTrue(text.contains("showWelcome: true"))
        assertTrue(text.contains("formatOnSave: false"))
    }

    @Test fun aWholeNumberFontSizeIsWrittenAsAWholeNumber() {
        assertEquals("fontSize: 16", SettingsText.format(Settings(fontSize = 16f)).lineSequence().first())
        assertEquals("fontSize: 13.5", SettingsText.format(Settings(fontSize = 13.5f)).lineSequence().first())
    }

    @Test fun everySettingIsOneLineAndTheOrderIsTheSettingsPages() {
        val lines = SettingsText.format(Settings()).split("\n")
        assertEquals(11, lines.size)
        assertEquals("fontSize", lines.first().substringBefore(':'))
        assertEquals("formatOnSave", lines.last().substringBefore(':'))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Copy the Current Settings as Text\", \"\") { copySettingsText() }"))
        assertTrue(act.contains("\"settings.copyText\" to { copySettingsText() }"))
        val helper = Regex("private fun copySettingsText\\(\\) \\{([\\s\\S]{0,400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("SettingsText.format(settingsFromPrefs())"))
        assertTrue(helper.contains("setClipboard(text)"))
    }
}
