package app.keyport.ide

import android.content.Context
import org.eclipse.tm4e.core.grammar.IGrammar
import org.eclipse.tm4e.core.registry.IGrammarSource
import org.eclipse.tm4e.core.registry.Registry

/**
 * THE GRAMMAR FOR A FENCE'S LANGUAGE, and the colour a slot is drawn in.
 *
 * This is the Android half of code highlighting and it is deliberately the smallest half: it reads the same
 * `textmate/languages.json` the editor reads, hands the grammar to tm4e once per language, and answers two questions -
 * "what grammar is `kotlin`" and "what colour is slot 3 in the theme on screen right now". Everything that can be
 * measured without a device is next door in MdCodeSpans and MdCodeTokenizer.
 *
 * WHY THE COLOURS COME FROM THE EDITOR'S SCHEME RATHER THAN A TABLE HERE. The pane sits beside the editor showing the
 * same file; a token that is one colour in the editor and another in the preview is worse than no colour at all. The
 * scheme is asked for its own constant per slot, so the preview follows a theme change for free - and `Pal.name` is
 * what the rest of the pane already follows.
 *
 * A grammar is loaded once and kept: parsing a tmLanguage file is milliseconds, and a preview redraws on scroll.
 */
object MdCodeHighlight {

    private val registry = Registry()

    /** scopeName -> the asset path languages.json names for it. */
    private val pathByScope = HashMap<String, String>()

    /** fence language (lowercase) -> scopeName. */
    private val scopeByLanguage = HashMap<String, String>()

    /** scopeName -> the grammar, or null when the file would not load (kept so a broken grammar is not retried). */
    private val grammars = HashMap<String, IGrammar?>()

    private var indexed = false

    @Synchronized
    private fun index(ctx: Context) {
        if (indexed) return
        indexed = true
        try {
            val json = ctx.assets.open("textmate/languages.json").bufferedReader().use { it.readText() }
            val arr = org.json.JSONObject(json).optJSONArray("languages") ?: return
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val name = o.optString("name").trim().lowercase()
                val scope = o.optString("scopeName").trim()
                val grammar = o.optString("grammar").trim()
                if (name.isNotEmpty() && scope.isNotEmpty() && grammar.isNotEmpty()) {
                    scopeByLanguage[name] = scope
                    pathByScope[scope] = grammar
                }
            }
        } catch (_: Throwable) {
            // A missing index is not a crash: every block falls back to one colour, which is the pane before this file.
        }
    }

    /**
     * The grammar for a fence's language tag, or null when this build has none.
     *
     * A null is not an error to report to the reader - the block is drawn in the pane's own colour, exactly as it was
     * before highlighting existed. What it must not do is throw on the drawing path.
     */
    @Synchronized
    fun grammarFor(ctx: Context, language: String?): IGrammar? {
        val lang = language?.trim()?.lowercase().orEmpty()
        if (lang.isEmpty()) return null
        index(ctx)
        val scope = scopeByLanguage[lang] ?: return null
        if (grammars.containsKey(scope)) return grammars[scope]
        val path = pathByScope[scope]
        val grammar = try {
            if (path == null) null else {
                // THE THREE-ARGUMENT FORM: this build's IGrammarSource has fromInputStream(InputStream, String,
                // Charset) and no one-argument overload - measured from the jar the app resolves, not assumed.
                registry.addGrammar(
                    IGrammarSource.fromInputStream(ctx.assets.open(path), path, java.nio.charset.StandardCharsets.UTF_8),
                )
                registry.grammarForScopeName(scope)
            }
        } catch (_: Throwable) {
            null
        }
        grammars[scope] = grammar
        return grammar
    }

    /**
     * The colour for a slot in the theme on screen, from the editor's own scheme.
     *
     * The mapping is the scheme's vocabulary, not a new one: a comment is COMMENT, a string and a number are LITERAL,
     * a keyword is KEYWORD, a function name is FUNCTION_NAME, a type is IDENTIFIER_NAME, a variable is IDENTIFIER_VAR and
     * punctuation is OPERATOR. The editor draws those same tokens with those same entries, which is what makes the
     * preview and the editor agree.
     */
    fun slotColor(slot: Int): Int {
        val scheme = Syntax.colorScheme()
        val key = when (slot) {
            MdCodeSpans.COMMENT -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.COMMENT
            MdCodeSpans.STRING -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.LITERAL
            MdCodeSpans.KEYWORD -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.KEYWORD
            MdCodeSpans.NUMBER -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.LITERAL
            MdCodeSpans.FUNCTION -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.FUNCTION_NAME
            MdCodeSpans.TYPE -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.IDENTIFIER_NAME
            MdCodeSpans.VARIABLE -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.IDENTIFIER_VAR
            MdCodeSpans.PUNCTUATION -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.OPERATOR
            else -> io.github.rosemoe.sora.widget.schemes.EditorColorScheme.TEXT_NORMAL
        }
        return scheme.getColor(key)
    }
}
