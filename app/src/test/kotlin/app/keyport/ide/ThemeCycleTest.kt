package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/**
 * Ctrl+Alt+T and the palette both cycle the theme, and the acceptance says the choice survives a restart.
 * The cycle and the parse are pure, so both are checked here without a device.
 */
class ThemeCycleTest {

    @Test fun fourCyclesComeBackToTheStart() {
        val store = SettingsStore()
        val start = store.current.theme
        repeat(Settings.THEMES.size) { store.cycleTheme() }
        assertEquals(start, store.current.theme)
    }

    @Test fun eachStepIsTheNextThemeInTheList() {
        val store = SettingsStore()
        val seen = ArrayList<String>()
        repeat(Settings.THEMES.size) { store.cycleTheme(); seen.add(store.current.theme) }
        val expected = Settings.THEMES.drop(1) + Settings.THEMES.first()
        assertEquals(expected, seen)
    }

    @Test fun everyCycleChangesTheTheme() {
        // a cycle that does nothing would pass a "comes back to the start" test four times over
        val store = SettingsStore()
        repeat(Settings.THEMES.size) {
            val before = store.current.theme
            store.cycleTheme()
            assertNotEquals(before, store.current.theme)
        }
    }

    @Test fun aThemeNotInTheListCyclesToTheFirstOne() {
        val store = SettingsStore(Settings(theme = "monokai"))
        assertEquals(Settings.THEMES.first(), store.current.theme)  // sanitized on the way in
        store.cycleTheme()
        assertEquals(Settings.THEMES[1], store.current.theme)
    }

    @Test fun theChoiceSurvivesASaveAndLoad() {
        val store = SettingsStore()
        store.cycleTheme(); store.cycleTheme()
        val saved = store.current.theme
        val reloaded = SettingsStore()
        val warnings = reloaded.loadJson(store.toJson())
        assertEquals(emptyList<String>(), warnings)
        assertEquals(saved, reloaded.current.theme)
    }

    @Test fun anUnknownThemeInTheFileIsAWarningNotASilentDefault() {
        val store = SettingsStore()
        val warnings = store.loadJson("""{"theme":"monokai"}""")
        assertEquals(Settings.THEMES.first(), store.current.theme)
        assertTrue(warnings.joinToString(), warnings.any { it.contains("theme") && it.contains("monokai") })
    }
}
