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
import io.github.rosemoe.sora.langs.textmate.registry.reader.LanguageDefinitionReader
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
        "go" to "source.python", "rs" to "source.rust",
        "ts" to "source.ts", "mts" to "source.ts", "cts" to "source.ts",
        "yaml" to "source.yaml", "yml" to "source.yaml", "toml" to "source.toml",
        "sql" to "source.sql", "dockerfile" to "source.dockerfile",
        "sh" to "source.shell", "bash" to "source.shell", "zsh" to "source.shell",
    )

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
        loadExtraGrammars()
        ready = true
    }

    /**
     * Loads the extra grammars, and says so when it cannot.
     *
     * Only the read and parse is caught. A definition file that cannot be parsed is reported by name and skipped,
     * because losing it costs nine languages while the rest of the app still works; but it must be reported,
     * since the only other symptom is a crash the first time someone opens one of those files. Anything thrown
     * while loading a definition that did parse is deliberately not caught: that is a real fault, and swallowing
     * it is how the app ends up with no colouring while looking healthy.
     */
    private fun loadExtraGrammars() {
        val path = "textmate/languages-extra.json"
        // Typed by inference, not as List<*>: loadGrammars takes List<GrammarDefinition>, and a star projection
        // does not satisfy it - which is what the first build of this change failed on (Syntax.kt:101).
        val defs = try {
            LanguageDefinitionReader.read(path)
        } catch (e: Throwable) {
            android.util.Log.e("KeyPort", "tm: $path -> unreadable: ${e.javaClass.simpleName}: ${e.message}; its grammars are not registered")
            return
        }
        if (defs.isEmpty()) {
            // LanguageDefinitionReader.read returns an empty list both for a file that declares no grammars and for
            // one it could not open (tryGetInputStream returns null when the asset is absent), so name the cause
            // instead of guessing: an asset that will not open is missing, which is a different defect from a file
            // that opens and declares nothing. A log that names the wrong cause is worse than no log.
            val ctx = appCtx
            val missing = ctx != null && try { ctx.assets.open(path).close(); false }
                catch (e: java.io.FileNotFoundException) { true } catch (e: Throwable) { false }
            android.util.Log.e("KeyPort", if (missing)
                "tm: $path -> missing; the extra languages have no grammar"
            else "tm: $path -> declares no grammars; the extra languages have no grammar")
            return
        }
        GrammarRegistry.getInstance().loadGrammars(defs)
        android.util.Log.i("KeyPort", "tm: $path -> ${defs.size} grammars")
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

    fun scopeFor(fileName: String): String? {
        if (fileName == "Dockerfile" || fileName == "Containerfile" || fileName.startsWith("Dockerfile.")) return "source.dockerfile"
        if (fileName == "Cargo.lock" || fileName == "Pipfile") return "source.toml"
        val ext = fileName.substringAfterLast('.', "").lowercase()
        return extToScope[ext]
    }

    fun languageName(scope: String?): String = when (scope) {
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
        else -> "Plain text"
    }

    fun language(scope: String?, filePath: String? = null, remoteClient: (() -> LspClient?)? = null, remoteUri: String? = null, remoteSync: ((String) -> Unit)? = null): Language {
        if (scope == null) return EmptyLanguage()
        // F13: say which grammar resolved. TextMateLanguage.create throws when the scope has no registered
        // grammar, so this line is the difference between "the grammar loaded" and "it silently fell back",
        // and it is the only place the app can answer that question. The exception still propagates as before.
        val base = try {
            TextMateLanguage.create(scope, true)
        } catch (e: Throwable) {
            android.util.Log.e("KeyPort", "tm: $scope -> not found")
            throw e
        }
        // The grammar's own scopeName, not just "something resolved": the acceptance property is the resolved id
        // per extension, and a row that only sees "resolved" would pass on .go mapped to some other grammar that
        // happens to exist. findGrammar is the same lookup create() just made, so this adds no new behaviour.
        val resolvedId = try { GrammarRegistry.getInstance().findGrammar(scope)?.scopeName } catch (e: Throwable) { null }
        android.util.Log.i("KeyPort", "tm: $scope -> resolved (${resolvedId ?: "unknown"})")
        if (scope == "source.python") return PythonLanguage(base, filePath)
        if (remoteClient != null && remoteUri != null && remoteSync != null && RemoteLangs.forScope(scope) != null) return RemoteCompletionLanguage(base, remoteClient, remoteUri, remoteSync)
        return base
    }
}
