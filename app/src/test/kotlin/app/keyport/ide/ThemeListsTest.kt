package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/** One drift at a time: each test makes a single disagreement and requires that one, and only that one. */
class ThemeListsTest {

    private val themes = listOf("darcula", "ayu-dark", "solarized_dark", "quietlight")
    private val pal = listOf("darcula", "ayu-dark", "solarized_dark", "quietlight")
    private val dark = setOf("darcula", "ayu-dark", "solarized_dark")
    private val files = listOf("darcula.json", "ayu-dark.json", "solarized_dark.json", "quietlight.json",
        "languages.json", "languages-extra.json")

    private fun problems(
        t: List<String> = themes,
        p: List<String> = pal,
        d: Set<String> = dark,
        a: List<String> = files,
    ) = ThemeLists.problems(t, p, d, a)

    @Test fun theFourListsAgreeSoNothingIsReported() {
        assertEquals(emptyList<String>(), problems())
    }

    @Test fun aThemeTheChromeCannotColourIsReported() {
        // the palette lost quietlight: the editor would render quietlight, the chrome darcula
        val p = problems(p = pal - "quietlight")
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("quietlight") && p[0].contains("Pal.table"))
    }

    @Test fun aPaletteRowNoListNamesIsReported() {
        val p = problems(p = pal + "monokai")
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("monokai") && p[0].contains("unreachable"))
    }

    @Test fun aThemeWithNoFileIsReported() {
        val p = problems(a = files - "quietlight.json")
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("quietlight") && p[0].contains("no assets/textmate/quietlight.json"))
    }

    @Test fun aThemeFileNoListNamesIsReported() {
        val p = problems(a = files + "monokai.json")
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("monokai") && p[0].contains("dead"))
    }

    @Test fun aDarkThemeThatIsNotAThemeIsReported() {
        val p = problems(d = dark + "monokai")
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("monokai") && p[0].contains("darkThemes"))
    }

    @Test fun aDuplicateInTheCycleIsReported() {
        val p = problems(t = themes + "darcula")
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("darcula") && p[0].contains("more than once"))
    }

    @Test fun anEmptyListIsReportedAndStops() {
        val p = problems(t = emptyList())
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].contains("empty"))
    }

    @Test fun theLanguagesFilesAreNotMistakenForThemes() {
        // languages.json and languages-extra.json sit in the same directory and must not be reported
        assertEquals(emptyList<String>(), problems(a = files + listOf("languages.json", "languages-extra.json")))
    }
}
