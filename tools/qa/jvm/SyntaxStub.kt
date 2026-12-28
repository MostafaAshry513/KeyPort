package app.keyport.ide

/*
 * THE STUB THAT LETS THE SNIPPET FAMILY RUN ON A BARE JVM, AND WHAT IT IS NOT.
 *
 * SnippetEngine.kt:931 calls Syntax.scopeFor(), and Syntax.kt imports android and the sora/tm4e registries - so the six
 * snippet test files (46 cases) could not be compiled or run without the Android toolchain, and every snippet claim
 * rested on a build nobody could reproduce outside Gradle. This file restores that.
 *
 * WHAT IS REAL, AND WHERE IT COMES FROM:
 *  - extToScope (Syntax.kt lines 29-88) and CONFIG_BY_EXT (Syntax.kt lines 195-198) are COPIED VERBATIM from Syntax.kt
 *    at commit 94ddd1a4. Nothing in them was retyped or simplified. If they drift from Syntax.kt the harness is testing
 *    a table that no longer exists, so a change to those two tables belongs here in the same commit.
 *  - ConfigNames.kt and DotenvName.kt are compiled AS THEMSELVES, not stubbed: both import nothing, so the name rules
 *    (a Gemfile, a .bashrc, a Dockerfile) are the real ones.
 *
 * WHAT IS NOT HERE, AND MUST NOT BE READ AS COVERED:
 *  - the grammar registry, the theme registry and every other sora dependency. This restores the syntax LOOKUP, not the
 *    editor's ability to colour a file. A green here says Snippets.languageForFile answered correctly; it says nothing
 *    about whether a .scss file is coloured, which only a device or the Android build can show.
 *  - snippetsAllowedFor, below, is a COPY of one line in PythonCompletion.kt:200 - that file imports android and the
 *    sora completion types and is not this lane's to change. Because it is a copy, SnippetPublishTest's
 *    aMemberAccessGetsNoSnippetsAndEverythingElseStillDoes asserts this copy and CANNOT fail here; its real coverage is
 *    the Android unit-test task. The line is marked where it stands.
 *
 * Measured with it: 46 cases across SnippetEngineTest, SnippetGroovyPhpTest, SnippetLanguageTest, SnippetPackSelectionTest,
 * SnippetPublishTest and SnippetStopPlacementTest - 46 ran, 0 failed. Every one of the five files that had never been
 * made to fail has since been made to fail through this harness, by one edit each.
 */
object Syntax {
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
        // RUBY WAS IN THE COMMENT TABLE AND NOWHERE ELSE. CommentSyntax has answered "# " for source.ruby since 0068
        // while the app shipped no grammar for it, so every .rb file opened as plain text - the extension mapped to
        // nothing and the status line said "no grammar for .rb". The grammar is vendored now and this line is what makes
        // it reachable. Lua stays out: CommentSyntax answers "-- " for source.lua, but no Lua grammar ships, and mapping
        // the extension to a scope with no grammar would only change which line the app logs.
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
    )
    private val CONFIG_BY_EXT = mapOf(
        "ini" to "source.toml", "cfg" to "source.toml", "conf" to "source.toml", "service" to "source.toml",
        "env" to "source.shell",
    )

    fun scopeFor(fileName: String): String? {
        ConfigNames.scope(fileName)?.let { return it }
        val ext = fileName.substringAfterLast('.', "").lowercase()
        return extToScope[ext] ?: CONFIG_BY_EXT[ext]
    }

    fun extensions(): Set<String> = (extToScope.keys + CONFIG_BY_EXT.keys).toSet()
}

/* COPIED, NOT INVENTED: PythonCompletion.kt:200 carries this one line, and that file imports android and the sora
 * completion types, so it cannot be compiled here. The copy means SnippetPublishTest's member-access case asserts a
 * copy rather than the product: in this harness it cannot fail, and its real coverage is the Android unit-test task.
 * Nothing else from PythonCompletion is stubbed and nothing in it is edited. */
internal fun snippetsAllowedFor(memberAccess: Boolean): Boolean = !memberAccess
