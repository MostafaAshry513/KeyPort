package app.keyport.ide

import android.content.Context
import android.util.Log
import io.github.rosemoe.sora.lang.EmptyLanguage
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.langs.textmate.TextMateColorScheme
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
import io.github.rosemoe.sora.langs.textmate.registry.GrammarRegistry
import io.github.rosemoe.sora.langs.textmate.registry.ThemeRegistry
import io.github.rosemoe.sora.langs.textmate.registry.model.DefaultGrammarDefinition
import io.github.rosemoe.sora.langs.textmate.registry.model.ThemeModel
import io.github.rosemoe.sora.langs.textmate.registry.provider.AssetsFileResolver
import io.github.rosemoe.sora.widget.schemes.EditorColorScheme
import org.eclipse.tm4e.core.registry.IGrammarSource
import org.eclipse.tm4e.core.registry.IThemeSource
import java.io.FileNotFoundException

/** TextMate syntax highlighting and themes, loaded from assets/textmate. */
object Syntax {
    private const val TAG = "KeyPortSyntax"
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
        loadAllIndexes()
        ready = true
    }

    /** The grammar indexes the app ships. */
    private val indexPaths = listOf("textmate/languages.json", "textmate/languages-extra.json")

    /**
     * Loads both grammar indexes and logs what each one produced.
     *
     * The result is the only record of a whole-index failure, so init must read it: a deleted or
     * truncated index used to leave every language missing with nothing in the log, because the
     * failure object was thrown away by `runCatching { }`.
     */
    fun loadAllIndexes(paths: List<String> = indexPaths) {
        for (path in paths) {
            val result = try {
                loadGrammarIndex(path)
            } catch (t: Throwable) {
                Log.e(TAG, "grammar index $path threw: ${t.message}", t)
                continue
            }
            val lost = result.failures.map { "${it.name} (${it.scopeName}) in ${it.grammar}: ${it.reason}" } +
                result.warnings
            if (lost.isEmpty()) {
                Log.i(TAG, "grammar index $path: ${result.loaded.size} grammars loaded")
            } else {
                Log.e(
                    TAG,
                    "grammar index $path: ${result.loaded.size} loaded, ${result.failures.size} failed, " +
                        "${result.warnings.size} incomplete: " + lost.joinToString("; "),
                )
            }
        }
    }

    /** One index entry that did not load, with enough detail to find it in the index. */
    data class GrammarLoadFailure(val name: String, val scopeName: String, val grammar: String, val reason: String)

    /**
     * What one index load produced: the scopes that registered, the entries that did not load, and
     * the entries that loaded without something they need (a language configuration drives folding,
     * so a grammar without one highlights but does not fold).
     */
    data class GrammarLoadResult(
        val loaded: List<String>,
        val failures: List<GrammarLoadFailure>,
        val warnings: List<String> = emptyList(),
    )

    private fun grammarSource(path: String): IGrammarSource {
        val stream = FileProviderRegistry.getInstance().tryGetInputStream(path)
            ?: throw FileNotFoundException(path)
        return IGrammarSource.fromInputStream(stream, path, null)
    }

    /**
     * Loads a grammar index one entry at a time. GrammarRegistry throws on a grammar file that is not
     * there and on a scopeName that disagrees with the index; loading the whole list in one call puts
     * that throw in the caller, so one bad entry silently drops every grammar listed after it. Here
     * a bad entry is recorded, logged with its name and reason, and the next entry still loads.
     */
    fun loadGrammarIndex(path: String): GrammarLoadResult {
        val text = FileProviderRegistry.getInstance().tryGetInputStream(path)
            ?.use { it.readBytes().toString(Charsets.UTF_8) }
            ?: return indexFailure(path, "index file not found")
        val parsed = runCatching { MiniJson.parse(text) }
        val root = parsed.getOrNull()
            ?: return indexFailure(path, "index is not valid JSON: " + (parsed.exceptionOrNull()?.message ?: parsed.exceptionOrNull().toString()))
        val entries = (root as? Map<*, *>)?.get("languages") as? List<*>
            ?: return indexFailure(
                path,
                "index has no languages list (top level is " +
                    (if (root is Map<*, *>) "an object with keys " + root.keys.joinToString(",") else root.javaClass.simpleName) + ")",
            )
        val loaded = ArrayList<String>()
        val failures = ArrayList<GrammarLoadFailure>()
        val warnings = ArrayList<String>()
        for (entry in entries) {
            val map = entry as? Map<*, *> ?: continue
            val name = map["name"] as? String ?: "?"
            val scope = map["scopeName"] as? String ?: ""
            val grammar = map["grammar"] as? String ?: ""
            val config = (map["languageConfiguration"] as? String)?.takeIf { it.isNotBlank() }
            val configPresent = config != null && runCatching {
                FileProviderRegistry.getInstance().tryGetInputStream(config)?.close()
            }.getOrNull() != null
            if (config != null && !configPresent) {
                val why = "$name ($scope): language configuration $config is missing, so it highlights but does not fold"
                warnings.add(why)
                Log.w(TAG, "grammar $name ($scope): language configuration $config is missing, so it highlights but does not fold")
            }
            try {
                val source = grammarSource(grammar)
                val definition = if (configPresent) {
                    DefaultGrammarDefinition.withLanguageConfiguration(source, config!!, name, scope)
                } else {
                    DefaultGrammarDefinition.withGrammarSource(source, name, scope)
                }
                GrammarRegistry.getInstance().loadGrammar(definition)
                loaded.add(scope)
            } catch (t: Throwable) {
                failures.add(GrammarLoadFailure(name, scope, grammar, t.toString()))
                Log.w(TAG, "grammar $name ($scope) from $grammar did not load: ${t.message}", t)
            }
        }
        return GrammarLoadResult(loaded, failures, warnings)
    }

    /** A whole-index failure: logged here, because the caller that forgets the result must not be the only record. */
    private fun indexFailure(path: String, reason: String): GrammarLoadResult {
        Log.e(TAG, "grammar index $path did not load: $reason")
        return GrammarLoadResult(emptyList(), listOf(GrammarLoadFailure("", "", path, reason)))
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
        val base = TextMateLanguage.create(scope, true)
        if (scope == "source.python") return PythonLanguage(base, filePath)
        if (remoteClient != null && remoteUri != null && remoteSync != null && RemoteLangs.forScope(scope) != null) return RemoteCompletionLanguage(base, remoteClient, remoteUri, remoteSync)
        return base
    }
}
