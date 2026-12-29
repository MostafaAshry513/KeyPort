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
    // READ FROM THE MAIN THREAD WHILE THE GRAMMAR INDEXES LOAD ON ANOTHER ONE, so both are volatile. ready is the
    // publish point: it is set only after both indexes are registered, and language() returns EmptyLanguage() until
    // then rather than logging "not found" for a grammar that simply has not arrived yet.
    @Volatile private var ready = false
    @Volatile private var starting = false
    /** Invoked on the main thread once the grammar indexes are registered, so open editors can take their language. */
    @Volatile var onReady: (() -> Unit)? = null

    val themes = listOf("darcula", "ayu-dark", "solarized_dark", "quietlight")
    val darkThemes = setOf("darcula", "ayu-dark", "solarized_dark")

    private val extToScope = mapOf(
        // PYTHON IS MORE THAN .py. A stub file (.pyi) is what a library ships its types as and what a reader opens to
        // find out what a function takes; .pxd and .pyx are Cython, which is Python with type declarations. All three
        // opened as plain text because the table had one extension for the language, and the status line named no
        // grammar for them. They take the Python grammar, the same way .tsx takes the TypeScript one.
        "py" to "source.python", "pyw" to "source.python",
        "pyi" to "source.python", "pxd" to "source.python", "pyx" to "source.python",
        "kt" to "source.kotlin", "kts" to "source.kotlin",
        "java" to "source.java",
        "js" to "source.js", "mjs" to "source.js", "cjs" to "source.js",
        // JSON WITH COMMENTS IS ITS OWN GRAMMAR, NOT THE JSON ONE. A .jsonc file used to resolve to no scope at all -
        // it opened as plain text - and mapping it to source.json would have coloured it as JSON while refusing the
        // comments the extension exists for. vscode ships the two as separate grammars (JSONC.tmLanguage.json declares
        // source.json.comments), and that file is vendored here unmodified.
        "json" to "source.json", "jsonc" to "source.json.comments",
        "xml" to "text.xml", "svg" to "text.xml",
        "html" to "text.html.basic", "htm" to "text.html.basic",
        "css" to "source.css",
        // THE TWO PREPROCESSORS OF THE LANGUAGE THE TREE ALREADY COLOURS. Most projects keep their styles in a .scss or
        // .less file and compile it, so the file a reader opens was grey while the output beside it was coloured. Both
        // grammars are vscode's, vendored unmodified; scss embeds the css grammar's own repository rules, less stands
        // alone.
        "scss" to "source.css.scss", "less" to "source.css.less",
        "md" to "text.html.markdown", "markdown" to "text.html.markdown",
        "c" to "source.c", "h" to "source.c",
        "cpp" to "source.cpp", "cc" to "source.cpp", "cxx" to "source.cpp", "c++" to "source.cpp",
        "hpp" to "source.cpp", "hh" to "source.cpp", "hxx" to "source.cpp", "h++" to "source.cpp", "ino" to "source.cpp",
        "go" to "source.go", "rs" to "source.rust",
        "ts" to "source.ts", "mts" to "source.ts", "cts" to "source.ts",
        // REACT FILES GET THEIR OWN GRAMMARS. .tsx and .jsx first took the base languages because the two React grammars
        // were not in the tree: the script half of a component was coloured and its tags were only partly scoped, which
        // was a coloured file instead of a grey one but not the right colours. Both are vendored now, unmodified from
        // vscode, and the scope names are vscode's own - note that JavaScript React declares source.js.jsx, not
        // source.jsx, so the extension table's key is that name and nothing else would resolve it.
        "tsx" to "source.tsx", "jsx" to "source.js.jsx",
        "yaml" to "source.yaml", "yml" to "source.yaml", "toml" to "source.toml",
        "sql" to "source.sql", "dockerfile" to "source.dockerfile",
        // LUA IS THE LAST LANGUAGE THAT WAS ANSWERED FOR EVERYWHERE BUT THE GRAMMAR. CommentSyntax has answered "-- "
        // for source.lua, SnippetEngine has a Lua pack and the markdown fence rule includes it, but no grammar shipped,
        // so every .lua file opened as plain text and this table deliberately mapped nothing to it - mapping an
        // extension to a scope with no grammar would only change which line the app logs. The grammar is vendored now
        // (vscode's extensions/lua, MIT) and this line is what makes it reachable.
        "lua" to "source.lua",
        // RUBY WAS IN THE COMMENT TABLE AND NOWHERE ELSE. CommentSyntax has answered "# " for source.ruby since 0068
        // while the app shipped no grammar for it, so every .rb file opened as plain text - the extension mapped to
        // nothing and the status line said "no grammar for .rb". The grammar is vendored now and this line is what makes
        // it reachable.
        "rb" to "source.ruby",
        // BUILD.GRADLE IS A GROOVY SCRIPT, AND IT OPENED AS PLAIN TEXT. The extension table named neither .gradle nor
        // .groovy, so the file an Android developer opens most often came up with no colours and no comment chord -
        // CommentSyntax had no entry for source.groovy either, because nothing could reach it. The grammar is vscode's
        // extensions/groovy, vendored unmodified; its own fileTypes are groovy and gvy, and .gradle is the extension
        // Gradle gives a build script, which vscode maps to the same scope for the same reason. build.gradle.kts is not
        // affected: kts resolves to source.kotlin before this line is reached.
        "groovy" to "source.groovy", "gradle" to "source.groovy", "gvy" to "source.groovy",
        // A .PHP FILE IS HTML WITH PHP ISLANDS IN IT, and it opened as plain text like Groovy did. The grammar is
        // vscode's extensions/php, vendored unmodified; .phtml is the same language under the extension PHP templates
        // use. It embeds the scopes this tree already ships (text.html.basic, source.css, source.js, source.json,
        // source.sql, text.xml), so nothing here is an unresolved include.
        "php" to "source.php", "phtml" to "source.php",
        // A MAKEFILE HAS NO EXTENSION, so its names live in ConfigNames; .mk and .make are the extensions a project gives
        // an included fragment of one, and they resolve to the same grammar the names do.
        "mk" to "source.makefile", "make" to "source.makefile",
        "sh" to "source.shell", "bash" to "source.shell", "zsh" to "source.shell",
    
        // SIX GRAMMARS THAT WERE IN THE TREE AND UNREACHABLE BY ANY FILE. languages-extra.json registered diff, dart,
        // LaTeX, PowerShell, C# and Swift; this table had no entry for a single one of their extensions, so scopeFor
        // answered null, the app fell back to plain text and the grammar was loaded, registered and never asked for -
        // which is why six grammars moved the measured bar by nothing. The extensions are vscode's own at ad79150, the
        // commit these grammars came from, read from each language's package.json rather than guessed:
        //   diff .diff .patch .rej; dart .dart; powershell .ps1 .psm1 .psd1 .pssc .psrc; csharp .cs .csx .cake;
        //   swift .swift; latex .tex .ltx .ctx.
        // AND THE SEVEN THAT ARE ONE GRAMMAR IN THIS TREE AND TWO IN VSCODE: vscode gives .sty .cls .bbx .cbx to a
        // "tex" language whose scope is text.tex, a grammar this tree does not ship. They are TeX source, so they take
        // the LaTeX grammar we do ship - the same decision the INI files got, coloured by the closest grammar there is
        // rather than left plain.
        "diff" to "source.diff", "patch" to "source.diff", "rej" to "source.diff",
        "dart" to "source.dart",
        "ps1" to "source.powershell", "psm1" to "source.powershell", "psd1" to "source.powershell",
        "pssc" to "source.powershell", "psrc" to "source.powershell",
        "cs" to "source.cs", "csx" to "source.cs", "cake" to "source.cs",
        "swift" to "source.swift",
        "tex" to "text.tex.latex", "ltx" to "text.tex.latex", "ctx" to "text.tex.latex",
        "sty" to "text.tex.latex", "cls" to "text.tex.latex", "bbx" to "text.tex.latex", "cbx" to "text.tex.latex",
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
        if (ready || starting) return
        starting = true
        val app = context.applicationContext
        appCtx = app
        FileProviderRegistry.getInstance().addFileProvider(AssetsFileResolver(app.assets))
        // THE THEME STAYS ON THIS THREAD: it is one small JSON file and the editor's colorScheme() needs it before the
        // first frame. THE TWO GRAMMAR INDEXES DO NOT: they are 2.4 MB of assets and every grammar the two indexes list,
        // measured at 1.82 s of a 4.1 s cold start on the main thread (logcat: languages.json at +0.99 s,
        // languages-extra.json at +1.82 s, "Skipped 121 frames"). They now load on a thread of their own and the first
        // frame does not wait for them: the document is on screen as plain text and the highlighting appears when the
        // grammars arrive.
        loadTheme(if (initialTheme in themes) initialTheme else themes[0])
        ThemeRegistry.getInstance().setTheme(if (initialTheme in themes) initialTheme else themes[0])
        Thread({
            val main = loadGrammarIndex("textmate/languages.json") { GrammarRegistry.getInstance().loadGrammars(it) }
            log(main.line)
            // the built-in index is required: a failure here was fatal before this line existed and stays fatal, so it
            // is rethrown on the main thread rather than swallowed on this one
            main.error?.let { err -> android.os.Handler(android.os.Looper.getMainLooper()).post { throw err }; return@Thread }
            val extra = loadGrammarIndex("textmate/languages-extra.json") { GrammarRegistry.getInstance().loadGrammars(it) }
            log(extra.line)
            ready = true
            // THE LINE A ROW WAITS ON. Any row that reads highlighting must wait for this, not for the first frame:
            // between the two the document is legitimately plain text, and a row that judged the first frame would
            // pass on a build where the grammars never arrive at all.
            log("syntax: grammars ready")
            android.os.Handler(android.os.Looper.getMainLooper()).post { onReady?.invoke() }
        }, "syntax-grammars").start()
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
     * EVERY EXTENSION THE EDITOR CAN COLOUR, from both extension tables. The snippet coverage test walks this instead of
     * carrying its own copy of the list: a copy can only confirm that it agrees with itself, and the list it was copied
     * from is the one that decides what the editor does.
     */
    fun extensions(): Set<String> = (extToScope.keys + CONFIG_BY_EXT.keys).toSet()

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

    /**
     * CONFIG FILES THE APP HAS NO GRAMMAR FOR, COLOURED BY THE CLOSEST ONE IT DOES. A Python developer opens .ini, .cfg,
     * .conf, .gitconfig, .editorconfig and .env far more often than they open a theme picker, and every one of them
     * opened grey: no grammar ships for INI or dotenv, so the extension table answered nothing. INI is TOML's ancestor -
     * [section], key = value, # comments are all INI - so the TOML grammar colours these files rather than leaving them
     * flat, the same trade .tsx makes with the TypeScript grammar. A dotenv file is shell assignment syntax with #
     * comments, so it takes the shell grammar.
     *
     * WHAT THIS DELIBERATELY DOES NOT DO. A format whose grammar the app does not ship and which is not close to one it
     * does - a .npmrc, a .babelrc - stays without a language.
     *
     * A MAKEFILE IS NOT ONE OF THOSE ANY MORE, and this paragraph used to say it was. It has its own grammar now, and
     * ConfigNames answers source.makefile for it by name; what was wrong before was that nothing shipped a grammar for
     * it, not that grey was the right answer. Colouring it with the SHELL grammar would still be wrong for the reason
     * above - it would paint targets as commands - and that is a different claim from "a Makefile stays grey", which is
     * the one that stopped being true.
     */
    private val CONFIG_BY_EXT = mapOf(
        "ini" to "source.toml", "cfg" to "source.toml", "conf" to "source.toml", "service" to "source.toml",
        "env" to "source.shell",
    )

    fun scopeFor(fileName: String): String? {
        // THE NAME RULES LIVE IN ConfigNames, WHICH IS PURE, so the case rule can be run on the host: these tables used
        // to be here and every one of them compared the name as it arrived, so `dockerfile` opened grey while
        // SymbolOutline drew a Dockerfile breadcrumb for it. See that file for what does not change.
        ConfigNames.scope(fileName)?.let { return it }
        val ext = fileName.substringAfterLast('.', "").lowercase()
        return extToScope[ext] ?: CONFIG_BY_EXT[ext]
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
        "source.json.comments" -> "JSON with Comments"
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
        "source.tsx" -> "TypeScript React"
        "source.js.jsx" -> "JavaScript React"
        "source.yaml" -> "YAML"
        "source.toml" -> "TOML"
        "source.sql" -> "SQL"
        "source.dockerfile" -> "Dockerfile"
        // RUBY IS NAMED BY ITS SCOPE, like every other language the table can answer. Without this line a .rb file
        // with the Ruby grammar loaded and the file coloured read "Plain text, no grammar for .rb" in the status
        // line - a statement about the file that the same tree contradicts.
        "source.ruby" -> "Ruby"
        // GROOVY IS NAMED FOR THE SAME REASON, and it is the language a build.gradle file resolves to: a scope the table
        // can answer with no name here read "Plain text, no grammar for .gradle" under a file that was coloured.
        "source.groovy" -> "Groovy"
        "source.php" -> "PHP"
        "source.ignore" -> "Ignore file"
        "source.makefile" -> "Makefile"
        "source.css.scss" -> "SCSS"
        "source.css.less" -> "Less"
        else -> extOf(fileName).let { if (it.isEmpty()) "Plain text" else "Plain text, no grammar for .$it" }
    }

    fun language(scope: String?, filePath: String? = null, remoteClient: (() -> LspClient?)? = null, remoteUri: String? = null, remoteSync: ((String) -> Unit)? = null, pythonRoot: String? = null, jediPath: String? = null): Language {
        if (scope == null) return EmptyLanguage()
        // NOT READY IS NOT "NO GRAMMAR": the indexes are still loading on their thread. Plain text until they are in;
        // onReady re-applies the language to every open editor, and only then can "not found" be a true statement.
        if (!ready) return EmptyLanguage()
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
        if (scope == "source.python") return PythonLanguage(base, filePath, pythonRoot, jediPath)
        if (remoteClient != null && remoteUri != null && remoteSync != null && RemoteLangs.forScope(scope) != null) return RemoteCompletionLanguage(base, remoteClient, remoteUri, remoteSync)
        // THE SNIPPET PACKS REACH THIS PATH, AND SO DO THE SCOPE RULES AND THE KEYWORD TABLES. This used to wrap only
        // when the file's language had a pack, which was right when the pack was all SnippetLanguage published. When
        // ScopedWords and KeywordTable were added the condition was left alone, so five scopes with a scope rule never
        // reached it and a .php or .groovy file kept the whole-buffer list - code with functions in it, offering another
        // function's locals. CompletionPath owns the question now, and CompletionPathTest walks every scope the editor
        // can open in both directions.
        if (CompletionPath.wraps(scope)) return SnippetLanguage(base, filePath)
        return base
    }
}
