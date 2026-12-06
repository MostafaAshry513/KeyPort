package app.keyport.ide

/**
 * The four theme names have to agree in three places: the cycle list (`Settings.THEMES`), the chrome
 * palette (`Pal.table`), and one `assets/textmate/<name>.json` per theme. Disagreement is silent, which is
 * why it needs a check rather than care:
 *
 *   - `Pal.p` falls back to darcula for a name it does not know (Pal.kt), so the chrome renders darcula
 *     while the editor uses the theme that was asked for, and nothing throws.
 *   - `Syntax.loadTheme` resolves `textmate/<name>.json` through the asset provider, so a name with no file
 *     is handed a stream that is not there.
 *
 * Pure Kotlin so the same judgement runs on the JVM and in the suite: the suite feeds it the real lists and
 * asset listing, and the unit test feeds it one drift at a time to prove each is caught.
 */
object ThemeLists {
    private val notThemes = setOf("languages", "languages-extra")

    /** Every disagreement, worded so a failure message says what broke. Empty means the lists agree. */
    fun problems(
        themes: List<String>,
        palNames: Collection<String>,
        darkThemes: Set<String>,
        assetNames: Collection<String>,
    ): List<String> {
        val out = ArrayList<String>()
        if (themes.isEmpty()) {
            out.add("the theme list is empty")
            return out
        }
        themes.groupingBy { it }.eachCount().filterValues { it > 1 }.keys.forEach {
            out.add("theme '$it' appears more than once in the cycle list")
        }
        val pal = palNames.toSet()
        themes.filter { it !in pal }.forEach {
            out.add("theme '$it' has no row in Pal.table, so the chrome would silently render darcula")
        }
        pal.filter { it !in themes }.forEach {
            out.add("Pal.table has '$it' but no list names it, so that palette row is unreachable")
        }
        darkThemes.filter { it !in themes }.forEach {
            out.add("darkThemes has '$it', which is not a theme")
        }
        val files = assetNames.filter { it.endsWith(".json") }
            .map { it.removeSuffix(".json") }.toSet() - notThemes
        themes.filter { it !in files }.forEach {
            out.add("theme '$it' has no assets/textmate/$it.json")
        }
        files.filter { it !in themes }.forEach {
            out.add("assets/textmate/$it.json exists but no list names '$it', so it is dead")
        }
        return out
    }
}
