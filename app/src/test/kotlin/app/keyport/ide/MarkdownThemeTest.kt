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

    /**
     * THE SCOPES THAT ENCLOSE EACH SCOPE IN THE GRAMMAR, read from the file's own nesting.
     *
     * A token's theme is decided by its whole scope STACK, not by its innermost name. Markdown puts a heading's text
     * (`entity.name.section.markdown`) inside `heading.N.markdown` inside `markup.heading.markdown`, so a theme that
     * colours `markup.heading` colours the heading's text, and quietlight does exactly that while adding bold on the
     * inner name. A check that read only the innermost name would call that heading text uncoloured in quietlight and
     * accuse a correct theme - the reader's fault, and the same class of mistake this file's selector reader had to fix
     * once already.
     *
     * The grammar is JSON and this reads it as text with an id per open object, because the test runs on the JVM without
     * an Android JSON implementation. Braces inside strings are skipped, and an object's name is recorded before its
     * children are walked in a second pass, because `"name"` is not always the first key of the object that declares it.
     */
    private val enclosing: Map<String, Set<String>> by lazy { enclosingScopes(markdown.readText()) }

    private fun enclosingScopes(text: String): Map<String, Set<String>> {
        val parent = HashMap<Int, Int>()
        val nameOf = HashMap<Int, String>()
        val open = ArrayList<Int>()
        var next = 0
        var i = 0
        var inString = false
        var escaped = false
        while (i < text.length) {
            val c = text[i]
            if (inString) {
                if (escaped) escaped = false
                else if (c == '\\') escaped = true
                else if (c == '"') inString = false
                i++
                continue
            }
            when (c) {
                '"' -> {
                    // the only string this reader needs is a name value, and it always follows the key "name"
                    val m = nameIn.find(text, i)
                    if (m != null && m.range.first == i) {
                        if (open.isNotEmpty()) nameOf[open[open.size - 1]] = m.groupValues[1]
                        i = m.range.last + 1
                        continue
                    }
                    inString = true
                }
                '{' -> {
                    next++
                    parent[next] = if (open.isEmpty()) 0 else open[open.size - 1]
                    open.add(next)
                }
                '}' -> if (open.isNotEmpty()) open.removeAt(open.size - 1)
            }
            i++
        }
        val out = HashMap<String, MutableSet<String>>()
        for ((id, name) in nameOf) {
            var p = parent[id] ?: 0
            while (p != 0) {
                nameOf[p]?.let { out.getOrPut(name) { HashSet() }.add(it) }
                p = parent[p] ?: 0
            }
        }
        return out
    }

    /** The scope and every scope that encloses it: the stack a token in that scope carries. */
    private fun stackOf(scope: String): Set<String> = enclosing[scope].orEmpty() + scope

    /**
     * A RULE'S SELECTOR AND THE SETTINGS IT SETS, in file order.
     *
     * The coverage case above asks whether a selector exists, and a selector is not a colour: a rule whose settings are
     * `{"fontStyle":"bold"}` matches the scope and leaves the text in the document's own foreground. That is exactly what
     * a grammar that never loaded looks like, which is the symptom this whole file was written for - so a theme can
     * cover all 31 visible scopes and still draw a heading in the default colour. This reader is the second half.
     */
    private val ruleIn = Regex("\\\"scope\\\"\\s*:\\s*(?:\\\"([^\\\"]*)\\\"|\\[([^\\]]*)\\])\\s*,\\s*\\\"settings\\\"\\s*:\\s*\\{([^}]*)\\}")

    private fun ruleSettings(file: File): List<Pair<List<String>, String>> =
        ruleIn.findAll(file.readText()).map { m ->
            val sels = (m.groupValues[1].ifEmpty { m.groupValues[2] }).replace("\"", "")
                .split(',').map { it.trim() }.filter { it.isNotEmpty() }
            sels to m.groupValues[3]
        }.toList()

    /**
     * The scopes whose distinction is the STYLE, not the colour: bold, italic, strikethrough and underline draw in the
     * document foreground on purpose in every theme that ships them, and a background is a colour of its own. Everything
     * else has to carry a foreground, or it draws plain - which is the 2026-12-27 symptom.
     */
    private val emphasis = listOf("markup.bold", "markup.italic", "markup.strikethrough", "markup.underline")

    /**
     * The visible scopes whose whole stack ends with no foreground and no stylistic distinction, merged in file order.
     *
     * MERGED, NOT LAST-RULE-WINS, because that is how a theme is resolved: a later rule overrides the properties it names
     * and leaves the others standing, so `markup.bold` setting a fontStyle under an earlier rule that set a foreground
     * still draws bold text in that colour. Reading only the last matching rule would call bold and italic uncoloured in
     * every theme that ships them.
     */
    private fun scopesWithNoColour(file: File): List<String> {
        val rules = ruleSettings(file)
        return visible().filter { scope ->
            val stack = stackOf(scope)
            var foreground = false
            var background = false
            for ((sels, body) in rules) {
                if (sels.any { sel -> stack.any { matches(it, sel) } }) {
                    if (body.contains("\"foreground\"")) foreground = true
                    if (body.contains("\"background\"")) background = true
                }
            }
            val styled = background || stack.any { s -> emphasis.any { e -> s == e || s.startsWith("$e.") } }
            !foreground && !styled
        }
    }

    @Test fun everyVisibleMarkdownScopeEndsWithAForegroundOrAFontStyle() {
        // ONE ASSERTION FOR ALL THE THEMES, keyed by name, for the reason the coverage case gives: a bare list of scopes
        // would not say which theme is short.
        val bare = bundled.associate { t -> t.name to scopesWithNoColour(t) }.filterValues { it.isNotEmpty() }
        assertEquals("a markdown scope a reader can see must end with a foreground or a stylistic distinction in every "
                + "bundled theme: a rule that sets neither draws the text in the default foreground, which is what a "
                + "grammar that never loaded looks like", emptyMap<String, List<String>>(), bare)
    }

    @Test fun aThemeThatOnlyBoldsAHeadingIsReportedByThatCase() {
        // THE FIXTURE THAT KEEPS THE CASE ABOVE FROM PASSING BY MEASURING NOTHING. Two themes are built from the grammar's
        // own scopes: one gives every scope a foreground, the other reduces the ATX heading and every scope that encloses
        // it to a fontStyle - the shape that shipped on 2026-12-27 and drew a heading in the default colour. The second
        // must be reported, and by the scopes that lost their colour, or the case above is a green that cannot go red.
        val dir = File("build/tmp/mdtheme-foreground-fixture").apply { mkdirs() }
        val target = "heading.1.markdown"
        val bolded = stackOf(target)
        val all = visible()
        fun theme(boldOnly: Boolean) = """{"tokenColors":[""" + all.joinToString(",") { s ->
            if (boldOnly && s in bolded) "{\"scope\":\"$s\",\"settings\":{\"fontStyle\":\"bold\"}}"
            else "{\"scope\":\"$s\",\"settings\":{\"foreground\":\"#c0ffee\"}}"
        } + "]}"
        val coloured = File(dir, "coloured.json").apply { writeText(theme(false)) }
        val boldOnly = File(dir, "boldonly.json").apply { writeText(theme(true)) }
        assertEquals("a theme that colours every visible scope reports nothing", emptyList<String>(), scopesWithNoColour(coloured))
        assertEquals("a theme that only bolds the ATX heading must be reported, by the heading and the scope that encloses it",
            listOf("heading.1.markdown", "markup.heading.markdown"), scopesWithNoColour(boldOnly))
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
