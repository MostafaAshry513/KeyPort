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

    val themes = listOf("darcula", "ayu-dark", "solarized_dark", "quietlight")
    val darkThemes = setOf("darcula", "ayu-dark", "solarized_dark")

    private val extToScope = mapOf(
        "py" to "source.python", "pyw" to "source.python",
        "kt" to "source.kotlin", "kts" to "source.kotlin",
        "java" to "source.java",
        "js" to "source.js", "mjs" to "source.js", "cjs" to "source.js",
        "json" to "source.json",
        "xml" to "text.xml", "svg" to "text.xml",
        "html" to "text.html.basic", "htm" to "text.html.basic",
        "css" to "source.css",
        "md" to "text.html.markdown", "markdown" to "text.html.markdown",
        "c" to "source.c", "h" to "source.c",
        "cpp" to "source.cpp", "cc" to "source.cpp", "cxx" to "source.cpp", "c++" to "source.cpp",
        "hpp" to "source.cpp", "hh" to "source.cpp", "hxx" to "source.cpp", "h++" to "source.cpp", "ino" to "source.cpp",
        "go" to "source.go", "rs" to "source.rust",
        "ts" to "source.ts", "mts" to "source.ts", "cts" to "source.ts",
        "yaml" to "source.yaml", "yml" to "source.yaml", "toml" to "source.toml",
        "sql" to "source.sql", "dockerfile" to "source.dockerfile",
        "sh" to "source.shell", "bash" to "source.shell", "zsh" to "source.shell",
    )

    /**
     * Where Syntax's one-line reports go: two at load time ("tm: <index> -> N grammars") and one per language a file
     * is opened with ("tm: <scope> -> resolved" or "-> not found"). MainActivity points this at logcat; a test can
     * collect the lines instead. The wording lives here only, because tools/qa/f13_grammar_rows.sh reads these lines
     * back out of logcat and compares them literally.
     */
    var log: (String) -> Unit = {}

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
        val main = loadGrammarIndex("textmate/languages.json") { GrammarRegistry.getInstance().loadGrammars(it) }
        log(main.line)
        // the built-in index is required: a failure here was fatal before this line existed and stays fatal
        main.error?.let { throw it }
        val extra = loadGrammarIndex("textmate/languages-extra.json") { GrammarRegistry.getInstance().loadGrammars(it) }
        log(extra.line)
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
    fun scopes(): Set<String> = extToScope.values.toSet()

    /**
     * The bare language id Diagnostics.check dispatches on, derived from [extToScope] rather than kept in a second
     * table. A bare id ("py") passes through, because the existing tests call with one. A TextMate scope resolves to
     * the canonical extension the map already gives it, which is why "source.rust" lands on "rs" and not "rust" -
     * the checker spells Rust "rs", and stripping the scope's last segment would have missed it.
     */
    fun langIdFor(scope: String?): String? {
        val s = scope?.trim()?.lowercase().orEmpty()
        if (s.isEmpty()) return null
        if (!s.contains('.')) return s
        return extToScope.entries.firstOrNull { it.value == s }?.key ?: s.substringAfterLast('.')
    }

    fun scopeFor(fileName: String): String? {
        if (fileName == "Dockerfile" || fileName == "Containerfile" || fileName.startsWith("Dockerfile.")) return "source.dockerfile"
        if (fileName == "Cargo.lock" || fileName == "Pipfile") return "source.toml"
        val ext = fileName.substringAfterLast('.', "").lowercase()
        return extToScope[ext]
    }

    /** The extension the status line can name, or "" when the name has none: a dotfile is a name, not an extension. */
    fun extOf(fileName: String?): String {
        val n = fileName ?: return ""
        val i = n.lastIndexOf('.')
        if (i <= 0 || i == n.length - 1) return ""
        return n.substring(i + 1).lowercase()
    }

    fun languageName(scope: String?, fileName: String? = null): String = when (scope) {
        "source.python" -> "Python"
        "source.kotlin" -> "Kotlin"
        "source.java" -> "Java"
        "source.js" -> "JavaScript"
        "source.json" -> "JSON"
        "text.xml" -> "XML"
        "text.html.basic" -> "HTML"
        "source.css" -> "CSS"
        "text.html.markdown" -> "Markdown"
        "source.shell" -> "Shell"
        "source.c" -> "C"
        "source.cpp" -> "C++"
        "source.go" -> "Go"
        "source.rust" -> "Rust"
        "source.ts" -> "TypeScript"
        "source.yaml" -> "YAML"
        "source.toml" -> "TOML"
        "source.sql" -> "SQL"
        "source.dockerfile" -> "Dockerfile"
        else -> extOf(fileName).let { if (it.isEmpty()) "Plain text" else "Plain text, no grammar for .$it" }
    }

    fun language(scope: String?, filePath: String? = null, remoteClient: (() -> LspClient?)? = null, remoteUri: String? = null, remoteSync: ((String) -> Unit)? = null): Language {
        if (scope == null) return EmptyLanguage()
        val base = try {
            TextMateLanguage.create(scope, true)
        } catch (t: Throwable) {
            // no registered grammar for this scope is the state the F13 rows exist to catch, so name it and rethrow:
            // whether the grammar is missing or the grammar itself failed to build are two different bugs
            val why = if (GrammarRegistry.getInstance().findGrammar(scope) == null) "not found" else "create failed: ${t.javaClass.simpleName}"
            log("tm: $scope -> $why")
            throw t
        }
        log("tm: $scope -> resolved")
        if (scope == "source.python") return PythonLanguage(base, filePath)
        if (remoteClient != null && remoteUri != null && remoteSync != null && RemoteLangs.forScope(scope) != null) return RemoteCompletionLanguage(base, remoteClient, remoteUri, remoteSync)
        return base
    }
}
