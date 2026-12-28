package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * VIEW: SET THE COLOR THEME - the theme list with the current one marked, applied through the same path Cycle Color
 * Theme uses so there is one place a theme is applied.
 */
class PickThemeTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"View: Set the Color Theme...\", \"\") { pickTheme() }"))
        assertTrue(act.contains("\"view.theme\" to { pickTheme() }"))
    }

    @Test fun thePickerMarksTheCurrentThemeAndAppliesTheChoice() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val pick = Regex("private fun pickTheme\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(pick.contains("val themes = Syntax.themes"))
        assertTrue("the current theme is named in the list", pick.contains("if (t == themeName) t + \"  (current)\" else t"))
        assertTrue(pick.contains("showList("))
        val apply = Regex("private fun applyTheme\\(next: String\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(apply.contains("themeName = next"))
        assertTrue(apply.contains("Pal.name = next"))
        assertTrue(apply.contains("Syntax.setTheme(next)"))
        assertTrue(apply.contains("ed.colorScheme = Syntax.colorScheme()"))
        assertTrue(apply.contains("prefs.edit().putString(\"theme\", next).apply()"))
    }

    @Test fun theCycleCommandUsesTheSameSteps() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val cycle = Regex("private fun cycleTheme\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        for (step in listOf("themeName = next", "Pal.name = next", "Syntax.setTheme(next)", "prefs.edit().putString(\"theme\", next).apply()")) {
            assertTrue("cycleTheme still does: $step", cycle.contains(step))
        }
    }
}
