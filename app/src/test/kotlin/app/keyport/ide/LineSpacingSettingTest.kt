package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: SET THE LINE SPACING - the multiplier survives the settings.json round trip, out-of-range values are clamped
 * rather than accepted, an old file without the key keeps 1.0, and the palette row, the id route and the prompt are wired.
 */
class LineSpacingSettingTest {
    @Test fun theDefaultIsTheEditorsOwn() {
        assertEquals(1.0f, Settings().lineSpacing)
    }

    @Test fun theValueSurvivesTheRoundTrip() {
        val parsed = SettingsCodec.parse(Settings(lineSpacing = 1.5f).toJson())
        assertEquals(1.5f, parsed.settings.lineSpacing)
        assertEquals(emptyList<String>(), parsed.warnings)
    }

    @Test fun outOfRangeValuesAreClamped() {
        assertEquals(Settings.SPACING_MAX, Settings(lineSpacing = 9f).sanitized().lineSpacing)
        assertEquals(Settings.SPACING_MIN, Settings(lineSpacing = 0.1f).sanitized().lineSpacing)
        assertEquals(1.0f, Settings(lineSpacing = Float.NaN).sanitized().lineSpacing)
    }

    @Test fun anOldFileWithoutTheKeyKeepsTheDefault() {
        val parsed = SettingsCodec.parse("{\n  \"fontSize\": 16\n}\n")
        assertEquals(1.0f, parsed.settings.lineSpacing)
    }

    @Test fun aWrongTypeIsAWarningAndNotACrash() {
        val parsed = SettingsCodec.parse("{\n  \"lineSpacing\": \"wide\"\n}\n")
        assertTrue(parsed.warnings.any { it.contains("lineSpacing") })
        assertEquals(1.0f, parsed.settings.lineSpacing)
    }

    @Test fun thePaletteRowTheIdRouteAndThePromptExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Set the Line Spacing...\", \"\") { setLineSpacing() }"))
        assertTrue(act.contains("\"settings.lineSpacing\" to { setLineSpacing() }"))
        val helper = Regex("private fun setLineSpacing\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the value is asked for", helper.contains("promptInput("))
        assertTrue("out-of-range is refused", helper.contains("Settings.SPACING_MIN") && helper.contains("Settings.SPACING_MAX"))
        assertTrue("it goes through the settings path", helper.contains("changeSettings { it.copy(lineSpacing = v) }"))
        assertTrue("both editors are set", helper.contains("listOf(ed1, ed2)"))
        assertTrue(act.contains("lineSpacing = lineSpacing"))
        assertTrue(act.contains("lineSpacing = s.lineSpacing"))
    }
}
