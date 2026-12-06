package app.keyport.ide

import android.content.Context
import io.github.rosemoe.sora.lang.EmptyLanguage
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.langs.textmate.TextMateColorScheme
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
import io.github.rosemoe.sora.langs.textmate.registry.GrammarRegistry
import io.github.rosemoe.sora.langs.textmate.registry.ThemeRegistry
import io.github.rosemoe.sora.langs.textmate.registry.model.ThemeModel
import io.github.rosemoe.sora.langs.textmate.registry.provider.AssetsFileResolver
import io.github.rosemoe.sora.widget.schemes.EditorColorScheme
import org.eclipse.tm4e.core.registry.IThemeSource

/** TextMate syntax highlighting and themes, loaded from assets/textmate. */
object Syntax {
    private var ready = false

    // One list, in Settings, because the cycle (MainActivity.cycleTheme, Settings.cycleTheme), the chrome
    // palette (Pal.table) and the theme files in assets all have to name the same four themes. A second
    // copy here is how the editor and the chrome end up on different themes with nothing thrown.
    val themes = Settings.THEMES
    val darkThemes = setOf("darcula", "ayu-dark", "solarized_dark")

    private var appCtx: Context? = null
    private val loadedThemes = HashSet<String>()

    /** Parses one theme file the first time it is needed (cold start only loads the active theme). */
    private fun loadTheme(name: String) {
        if (!loadedThemes.add(name)) return
        val path = "textmate/$name.json"
        val source = IThemeSource.fromInputStream(
            FileProviderRegistry.getInstance().tryGetInputStream(path), path, null,
        )
        val model = ThemeModel(source, name)
        model.isDark = name in darkThemes
        ThemeRegistry.getInstance().loadTheme(model)
    }

    fun init(context: Context, initialTheme: String) {
        if (ready) return
        val app = context.applicationContext
        appCtx = app
        FileProviderRegistry.getInstance().addFileProvider(AssetsFileResolver(app.assets))
        loadTheme(if (initialTheme in themes) initialTheme else themes[0])
        ThemeRegistry.getInstance().setTheme(if (initialTheme in themes) initialTheme else themes[0])
        GrammarRegistry.getInstance().loadGrammars("textmate/languages.json")
        runCatching { GrammarRegistry.getInstance().loadGrammars("textmate/languages-extra.json") }
        ready = true
    }

    fun setTheme(name: String) {
        loadTheme(name)
        ThemeRegistry.getInstance().setTheme(name)
    }

    // Note: the completion popup's selected-row colour is derived in the fork's
    // DefaultCompletionItemAdapter (row = COMPLETION_WND_TEXT_PRIMARY at ~20% alpha, resolved at bind
    // time) because a scheme-level override here did not survive to the adapter (run 47196096497
    // frames still showed the 0xffeeeeee default).
    fun colorScheme(): EditorColorScheme = TextMateColorScheme.create(ThemeRegistry.getInstance())

    /** Every TextMate scope a file name can produce. The diagnostics coverage test walks this. */
    fun scopes(): Set<String> = SyntaxMap.extToScope.values.toSet()

    /**
     * The bare language id Diagnostics.check dispatches on, derived from [extToScope] rather than kept in a second
     * table. A bare id ("py") passes through, because the existing tests call with one. A TextMate scope resolves to
     * the canonical extension the map already gives it, which is why "source.rust" lands on "rs" and not "rust" -
     * the checker spells Rust "rs", and stripping the scope's last segment would have missed it.
     */
    /** See [SyntaxMap.langIdFor]: the table lives there so it can be checked on the JVM. */
    fun langIdFor(scope: String?): String? = SyntaxMap.langIdFor(scope)

    /** See [SyntaxMap.scopeFor]: the table lives there so it can be checked on the JVM. */
    fun scopeFor(fileName: String): String? = SyntaxMap.scopeFor(fileName)

    /** See [SyntaxMap.languageName]: the table lives there so it can be checked on the JVM. */
    fun languageName(scope: String?): String = SyntaxMap.languageName(scope)

    fun language(scope: String?, filePath: String? = null, remoteClient: (() -> LspClient?)? = null, remoteUri: String? = null, remoteSync: ((String) -> Unit)? = null): Language {
        if (scope == null) return EmptyLanguage()
        val base = TextMateLanguage.create(scope, true)
        if (scope == "source.python") return PythonLanguage(base, filePath)
        if (remoteClient != null && remoteUri != null && remoteSync != null && RemoteLangs.forScope(scope) != null) return RemoteCompletionLanguage(base, remoteClient, remoteUri, remoteSync)
        return base
    }
}
