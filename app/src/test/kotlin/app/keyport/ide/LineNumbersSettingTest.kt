package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * VIEW: TOGGLE LINE NUMBERS - the setting survives the settings.json round trip, an old file without the key keeps the
 * default, and the palette row, the id route and the toggle are wired.
 */
class LineNumbersSettingTest {
    @Test fun theDefaultIsOn() {
        assertTrue(Settings().lineNumbers)
    }

    @Test fun theValueSurvivesTheRoundTrip() {
        val off = Settings(lineNumbers = false)
        val parsed = SettingsCodec.parse(off.toJson())
        assertFalse("a settings file that says off must come back off", parsed.settings.lineNumbers)
        assertEquals(emptyList<String>(), parsed.warnings)
        assertTrue(SettingsCodec.parse(Settings(lineNumbers = true).toJson()).settings.lineNumbers)
    }

    @Test fun anOldFileWithoutTheKeyKeepsTheDefault() {
        val old = "{\n  \"fontSize\": 16,\n  \"wordWrap\": true\n}\n"
        val parsed = SettingsCodec.parse(old)
        assertTrue(parsed.settings.lineNumbers)
        assertEquals(16f, parsed.settings.fontSize)
    }

    @Test fun aWrongTypeIsAWarningAndNotACrash() {
        val parsed = SettingsCodec.parse("{\n  \"lineNumbers\": \"yes\"\n}\n")
        assertTrue(parsed.warnings.any { it.contains("lineNumbers") })
        assertTrue(parsed.settings.lineNumbers)
    }

    @Test fun thePaletteRowTheIdRouteAndTheToggleExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"View: Toggle Line Numbers\", \"\") { toggleLineNumbers() }"))
        assertTrue(act.contains("\"view.lineNumbers\" to { toggleLineNumbers() }"))
        val helper = Regex("private fun toggleLineNumbers\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("both editors are set", helper.contains("listOf(ed1, ed2)"))
        assertTrue(helper.contains("setLineNumberEnabled(lineNumbersOn)"))
        assertTrue("the state is persisted", helper.contains("putBoolean(\"lineNumbers\""))
        assertTrue("the settings file is rewritten", helper.contains("persistSettingsFile()"))
        assertTrue("the settings carry the value", act.contains("lineNumbers = lineNumbersOn"))
        assertTrue("the value is applied on load", act.contains("lineNumbersOn = s.lineNumbers"))
    }
}
