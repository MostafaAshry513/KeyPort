package app.keyport.ide

/**
 * File name to TextMate scope to language, with no Android and no editor in it, so the mapping can be checked
 * on the JVM. `Syntax` keeps the grammar registry, the theme loading and the editor objects; the tables that
 * decide what a file is highlighted as live here.
 *
 * The mapping is where highlighting breaks quietly: a file whose extension resolves to nothing opens as plain
 * text and looks like a theme with no colours, and a wrong entry highlights a file with a plausible but wrong
 * grammar. Nothing throws either way.
 */
object SyntaxMap {
    val extToScope: Map<String, String> = mapOf(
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

    /** The scope a file name is highlighted with, or null for plain text. */
    fun scopeFor(fileName: String): String? {
        // The extension is lowercased below, so the names without one are matched the same way: "dockerfile"
        // and "PIPFILE" are the same file as "Dockerfile" and "Pipfile" to a user who typed them.
        val lower = fileName.lowercase()
        if (lower == "dockerfile" || lower == "containerfile" || lower.startsWith("dockerfile.")) return "source.dockerfile"
        if (lower == "cargo.lock" || lower == "pipfile") return "source.toml"
        return extToScope[lower.substringAfterLast('.', "")]
    }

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
}
