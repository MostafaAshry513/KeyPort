package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * THE DEFAULT THEME CAN COLOUR WHAT THE MARKDOWN GRAMMAR EMITS, WHICH IS NOT TRUE OF THE GRAMMAR LOADING.
 *
 * On 2026-12-27 a device measured four files on one build with darcula: app.py coloured (maxsat 170), hello.kt coloured
 * (146), probe.toml coloured (46), and fences2.md did not (11), while its status line read "Markdown ... Title" - so the
 * grammar resolved and parsed and the paint never arrived. The reason was in the theme: the markdown grammar emits
 * `heading.1.markdown` for an ATX heading (markdown.tmLanguage.json:2195), and darcula's one markup rule covered
 * `markup.heading` (darcula.json), which matches the SETEXT headings and nothing else. Of the 69 scopes the grammar
 * emits, 9 had a rule.
 *
 * A grammar that loads and a theme that ignores it look identical on screen, and the grammar is the one that gets
 * blamed. This holds the other half: every scope a reader can SEE in a markdown file has a rule in the theme, and each
 * one is claimed by exactly one selector - a second selector matching the same scope is how a rule gets added and
 * changes nothing, because the later one wins.
 *
 * IT IS PARAMETERISED OVER THE BUNDLED THEMES, discovered from the assets directory rather than listed, so a theme
 * added tomorrow has to answer these questions before it can land and the questions do not have to be written again
 * for it. The other three had the same gap darcula had: ayu-dark covered 14 of the 31 visible scopes, quietlight 10 and
 * solarized_dark 14, and every one of them missed `heading.N.markdown` - so on those themes an ATX heading drew in the
 * default foreground and looked exactly like a grammar that never loaded.
 *
 * The single-claim half stays on darcula on purpose. The other three carry doubles inside their GENERAL rules
 * (`string` against `string.other.link` in ayu-dark, `entity.name` against `entity.name.tag`, `constant`,
 * `constant.character` and `constant.character.escape` in quietlight, `markup.bold` twice in quietlight and
 * solarized_dark). Resolving one of those is a colour decision for that theme - which of the two rules should win - and
 * it changes what the theme draws today, so it is not made here.
 *
 * Not checked here: the colour that comes out. This is selectors against scopes, and the device measurement is what
 * says the pixels moved.
 */
class MarkdownThemeTest {
    private val assets = File("src/main/assets")
    private val markdown = File(assets, "textmate/markdown/syntaxes/markdown.tmLanguage.json")
    private val theme = File(assets, "textmate/darcula.json")

    /**
     * Every theme the app bundles, discovered rather than listed: a theme file added to the assets is a theme a reader
     * can select, and it must answer the same questions the default one does. `languages*.json` are grammar manifests,
     * not themes.
     */
    private val bundled: List<File> = File(assets, "textmate")
        .listFiles { f -> f.isFile && f.name.endsWith(".json") && !f.name.startsWith("languages") }
        ?.sortedBy { it.name } ?: emptyList()

    private val nameIn = Regex("\"name\"\\s*:\\s*\"([^\"]+)\"")
    private val scopeIn = Regex("\"scope\"\\s*:\\s*(?:\"([^\"]*)\"|\\[([^\\]]*)\\])")

    /**
     * Scopes that carry no text of their own, so the theme has nothing to colour: `meta.*` marks a region and
     * `punctuation.*` marks a delimiter, and both inherit the document foreground by design. `Markdown` is the name of
     * the whole document, not a token in it.
     */
    private val notText = Regex("^(meta\\.|punctuation\\.|Markdown$)")

    private fun scopesOf(file: File): Set<String> =
        nameIn.findAll(file.readText()).map { it.groupValues[1] }.toSet()

    /**
     * A theme's selectors in file order, which is the order that decides which rule wins.
     *
     * THE QUOTES COME OFF THE ARRAY FORM. `"scope": ["a", "b"]` is how a vscode theme writes several selectors, and the
     * first version of this reader kept the quotes, so every selector of an array-form theme read as `"a"` and matched
     * nothing - ayu-dark, quietlight and solarized_dark all write their scopes that way, and parameterising over them
     * without this would have reported all three as fully uncovered, which is a bug in the test rather than a finding
     * about a theme.
     */
    private fun selectors(of: File): List<String> = scopeIn.findAll(of.readText())
        .flatMap { m -> (m.groupValues[1].ifEmpty { m.groupValues[2] }).replace("\"", "").split(',').asSequence() }
        .map { it.trim() }
        .filter { it.isNotEmpty() }
        .toList()

    private fun matches(scope: String, selector: String): Boolean {
        // a leading '-' is vscode's "not this scope" and this theme does not use it, so it is stripped rather than read
        val s = selector.removePrefix("-").trim()
        return scope == s || scope.startsWith("$s.")
    }

    private fun visible() = scopesOf(markdown).filter { !notText.containsMatchIn(it) }.sorted()

    @Test fun everyVisibleMarkdownScopeHasARuleInEveryBundledTheme() {
        // ONE ASSERTION FOR ALL THE THEMES, KEYED BY NAME: a bare list of scopes would not say which theme is short.
        val uncovered = bundled.associate { t ->
            val all = selectors(t)
            t.name to visible().filter { scope -> all.none { matches(scope, it) } }
        }.filterValues { it.isNotEmpty() }
        assertEquals("a markdown scope a reader can see must have a selector in every bundled theme, or it draws in the "
                + "default foreground and looks like a grammar that never loaded", emptyMap<String, List<String>>(), uncovered)
    }

    @Test fun everyBundledThemeIsDiscovered() {
        // the guard on the guard: a discovery that found nothing would make the test above pass by measuring nothing
        assertEquals("the four themes the app ships", listOf("ayu-dark.json", "darcula.json", "quietlight.json", "solarized_dark.json"),
            bundled.map { it.name })
    }

    @Test fun theScopesTheDeviceFoundGreyAreTheOnesWithARuleInEveryTheme() {
        // the four the fixture exercised: an ATX heading, the heading's text, bold, and the fence marker
        val wanted = listOf("heading.1.markdown", "entity.name.section.markdown", "markup.bold.markdown",
                            "markup.fenced_code.block.markdown")
        for (t in bundled) {
            val all = selectors(t)
            for (s in wanted) assertTrue("$s is grey on ${t.name} and must have a selector", all.any { matches(s, it) })
        }
    }

    @Test fun oneSelectorClaimsEachVisibleScope() {
        // A SECOND MATCHING SELECTOR IS HOW A RULE GETS ADDED AND CHANGES NOTHING: the later one wins, so widening an
        // early rule under a later one is a no-op that reads like a fix. This is also why the fenced-code rule names
        // `fenced_code.block.language` once instead of that plus its two children - the prefix already covers them.
        val all = selectors(theme)
        val doubled = visible().map { s -> s to all.filter { matches(s, it) } }.filter { it.second.size > 1 }
        assertEquals("each visible scope is claimed by one selector", emptyList<Pair<String, List<String>>>(), doubled)
    }
}
