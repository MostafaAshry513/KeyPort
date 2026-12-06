package app.keyport.ide

/**
 * One language, described once.
 *
 * Language knowledge used to live in seven conversion functions (Syntax.scopeFor, EditOps.commentPrefix,
 * SnippetEngine.languageForFile, SnippetEngine.lineComment, SymbolOutline.languageFor, RemoteLangs.forScope,
 * RemoteLangs.languageId) plus the diagnostics dispatch and the bracket masks. Nothing compared them, so each one was
 * wrong in a different language: EditOps returned null for Ruby where SnippetEngine returned "#", SnippetEngine
 * returned "//" for Dockerfile where EditOps returned "#", and both disagreed with the truth for HTML, XML, CSS and
 * Markdown. Every consumer now looks up a [LangSpec] instead of carrying its own table.
 *
 * [scope] is the TextMate scope and the key: it is what Doc.scope holds, and the grammar registry is keyed on it.
 * A language without a grammar in assets/textmate is not in this table, and that is deliberate: a language the app
 * cannot highlight is not a language it should guess a comment token for.
 */
class LangSpec(
    /** TextMate scope, e.g. "source.python". The identity of a language in this app. */
    val scope: String,
    /** Canonical id used by diagnostics, snippets and the LSP. */
    val id: String,
    /** Lowercase file extensions, no dot. */
    val extensions: List<String>,
    /** Exact file names, for languages that are recognised by name rather than extension. */
    val names: List<String> = emptyList(),
    /** LSP languageId where the server uses a different word than [id], e.g. "typescript" for source.ts. */
    val lspId: String = id,
    /** The line comment token without a trailing space, or "" when the language has no line comment. */
    val lineComment: String = "",
    /** Opening and closing token of the block comment, or null when the language has none. */
    val blockComment: Pair<String, String>? = null,
    /** SymbolOutline's vocabulary where it differs from [id]. */
    val outline: String = id,
    /** Which local diagnostics apply. */
    val checker: Checker = Checker.NONE,
    /** What the status bar calls it. */
    val display: String,
) {
    enum class Checker { NONE, BRACKETS, JSON, PYTHON }
}

object Languages {
    /** Every scope that has a grammar in assets/textmate, and nothing else. */
    val all: List<LangSpec> = listOf(
        LangSpec("source.python", "python", listOf("py", "pyw", "pyi"), lineComment = "#",
            blockComment = "\"\"\"" to "\"\"\"", checker = LangSpec.Checker.PYTHON, display = "Python"),
        LangSpec("source.kotlin", "kotlin", listOf("kt", "kts"), lineComment = "//",
            blockComment = "/*" to "*/", checker = LangSpec.Checker.BRACKETS, display = "Kotlin"),
        LangSpec("source.java", "java", listOf("java"), lineComment = "//",
            blockComment = "/*" to "*/", checker = LangSpec.Checker.BRACKETS, display = "Java"),
        LangSpec("source.js", "javascript", listOf("js", "jsx", "mjs", "cjs"), lineComment = "//",
            blockComment = "/*" to "*/", outline = "js", checker = LangSpec.Checker.BRACKETS, display = "JavaScript"),
        LangSpec("source.ts", "javascript", listOf("ts", "tsx", "mts", "cts"), lspId = "typescript",
            lineComment = "//", blockComment = "/*" to "*/", outline = "js", checker = LangSpec.Checker.BRACKETS, display = "TypeScript"),
        LangSpec("source.json", "json", listOf("json", "jsonc"), checker = LangSpec.Checker.JSON, display = "JSON"),
        LangSpec("source.c", "c", listOf("c", "h"), lineComment = "//", blockComment = "/*" to "*/",
            checker = LangSpec.Checker.BRACKETS, display = "C"),
        LangSpec("source.cpp", "cpp", listOf("cpp", "cc", "cxx", "c++", "hpp", "hh", "hxx", "h++", "ino"),
            lineComment = "//", blockComment = "/*" to "*/", outline = "c", checker = LangSpec.Checker.BRACKETS, display = "C++"),
        LangSpec("source.go", "go", listOf("go"), lineComment = "//", blockComment = "/*" to "*/",
            checker = LangSpec.Checker.BRACKETS, display = "Go"),
        LangSpec("source.rust", "rust", listOf("rs"), lineComment = "//", blockComment = "/*" to "*/",
            checker = LangSpec.Checker.BRACKETS, display = "Rust"),
        LangSpec("source.yaml", "yaml", listOf("yaml", "yml"), lineComment = "#", display = "YAML"),
        LangSpec("source.toml", "toml", listOf("toml"), names = listOf("Cargo.lock", "Pipfile"), lineComment = "#", display = "TOML"),
        LangSpec("source.sql", "sql", listOf("sql"), lineComment = "--", blockComment = "/*" to "*/", display = "SQL"),
        LangSpec("source.dockerfile", "dockerfile", listOf("dockerfile"),
            names = listOf("Dockerfile", "Containerfile"), lineComment = "#", outline = "docker", display = "Dockerfile"),
        LangSpec("source.shell", "shell", listOf("sh", "bash", "zsh"), lineComment = "#", display = "Shell"),
        LangSpec("text.xml", "xml", listOf("xml", "svg"), blockComment = "<!--" to "-->", display = "XML"),
        LangSpec("text.html.basic", "html", listOf("html", "htm"), blockComment = "<!--" to "-->", display = "HTML"),
        LangSpec("source.css", "css", listOf("css"), blockComment = "/*" to "*/", display = "CSS"),
        LangSpec("text.html.markdown", "markdown", listOf("md", "markdown"), blockComment = "<!--" to "-->", display = "Markdown"),
    )

    private val byScope: Map<String, LangSpec> = all.associateBy { it.scope }

    private val byName: Map<String, LangSpec> = all
        .flatMap { s -> s.names.map { it.lowercase() to s } }
        .toMap()

    private val byExtension: Map<String, LangSpec> = all
        .flatMap { s -> s.extensions.map { it to s } }
        .toMap()

    private val byId: Map<String, LangSpec> = all.groupBy { it.id }.mapValues { it.value.first() }

    /** The spec for a TextMate scope, or null when the app has no grammar for it. */
    /**
     * The status bar's name for a document. A language the table knows gets its display name; a file it does not know
     * gets a line that says so and names the extension, because the alternative is a bare "Plain text" that is
     * indistinguishable from a grammar that loaded and produced nothing.
     */
    fun statusName(scope: String?, fileName: String?): String {
        forScope(scope)?.let { return it.display }
        val ext = fileName?.substringAfterLast('.', "")?.lowercase().orEmpty()
        val noDot = fileName == null || ext == fileName.lowercase()
        return if (ext.isEmpty() || noDot) "Plain text" else "Plain text, no grammar for .$ext"
    }

    fun forScope(scope: String?): LangSpec? = byScope[scope?.trim()]

    /**
     * A scope, a file name, an extension or a bare id: the table resolves all four, so a caller that holds any one of
     * them gets the same spec. "source.json", "a.json", "json" and "jsonc" all answer with the json spec.
     */
    fun of(token: String?): LangSpec? {
        val t = token?.trim()?.lowercase().orEmpty()
        if (t.isEmpty()) return null
        byScope[t]?.let { return it }
        byName[t]?.let { return it }
        val ext = t.substringAfterLast('.', "")
        if (ext.isNotEmpty()) byExtension[ext]?.let { return it }
        byExtension[t]?.let { return it }
        return byId[t]
    }

    /**
     * The spec for a file name: exact name first (Dockerfile, Cargo.lock), then extension.
     * Null means the app does not support the language, and callers must not guess a comment token for it.
     */
    fun forFile(name: String?): LangSpec? {
        val n = name?.substringAfterLast('/')?.substringAfterLast('\\')?.trim().orEmpty()
        if (n.isEmpty()) return null
        byName[n.lowercase()]?.let { return it }
        val ext = n.substringAfterLast('.', "").lowercase()
        if (ext.isEmpty()) return null
        return byExtension[ext]
    }

    /**
     * The scope for a file name, which is what Doc.scope holds. Null when the language is unsupported, so a .rb file
     * gets no highlighting rather than the highlighting of whatever its extension resembles.
     */
    fun scopeFor(name: String?): String? = forFile(name)?.scope
}
