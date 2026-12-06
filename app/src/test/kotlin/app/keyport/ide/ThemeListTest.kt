package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/**
 * The real lists and the real packaged asset directory, fed to the judgement ThemeListsTest exercises one
 * drift at a time. This is the row that fails when someone adds a theme to one place and misses another.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class ThemeListTest {

    @Test fun theThemeListsAndTheThemeFilesAgree() {
        val assets = RuntimeEnvironment.getApplication().assets.list("textmate")?.toList() ?: emptyList()
        assertTrue("assets/textmate listed nothing, so the check did not run", assets.isNotEmpty())
        val problems = ThemeLists.problems(Settings.THEMES, Pal.themeNames, Syntax.darkThemes, assets)
        assertTrue(problems.joinToString("\n"), problems.isEmpty())
    }
}
