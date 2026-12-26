package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The `formatOnSave` setting: the key parses, it survives the round trip through the file, and a bad value is a warning
 * rather than a crash.
 *
 * The round-trip case is not ceremony here: two fields in this object were added without their predecessor's comma and
 * the file stopped parsing, which the round-trip test is what caught. A new key that emits invalid JSON is worse than no
 * key at all.
 */
class FormatOnSaveSettingTest {

    @Test fun theKeyParsesAndSurvivesTheRoundTrip() {
        val r = SettingsCodec.parse("{\"formatOnSave\": true}", Settings())
        assertTrue(r.settings.formatOnSave)
        assertTrue("no warnings for a well formed key: " + r.warnings, r.warnings.isEmpty())
        val json = r.settings.toJson()
        assertTrue("the key is written back: $json", json.contains("\"formatOnSave\": true"))
        val again = SettingsCodec.parse(json, Settings())
        assertTrue(again.settings.formatOnSave)
        assertTrue("the file this app writes must parse: " + again.warnings, again.warnings.isEmpty())
    }

    @Test fun itIsOffByDefault() {
        assertFalse(Settings().formatOnSave)
        assertTrue(Settings().toJson().contains("\"formatOnSave\": false"))
    }

    @Test fun aValueThatIsNotABooleanIsAWarningAndLeavesTheDefault() {
        val r = SettingsCodec.parse("{\"formatOnSave\": \"yes\"}", Settings())
        assertFalse(r.settings.formatOnSave)
        assertTrue("the warning names the key: " + r.warnings, r.warnings.any { it.startsWith("formatOnSave") })
    }

    @Test fun theWholeFileStillParsesWithTheNewKeyInIt() {
        val json = Settings().toJson()
        val r = SettingsCodec.parse(json, Settings())
        assertTrue("every key this app writes must be one it can read: " + r.warnings, r.warnings.isEmpty())
    }
}
