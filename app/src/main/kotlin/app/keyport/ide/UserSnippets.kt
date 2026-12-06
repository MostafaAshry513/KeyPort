package app.keyport.ide

import java.io.File

/**
 * A snippet the user wrote, in the shape VS Code's snippet files use. [scope] holds the languages it
 * applies to; empty means every language.
 */
data class UserSnippet(
    val prefix: String,
    val name: String,
    val body: String,
    val description: String = "",
    val scope: List<String> = emptyList()
) {
    fun asSnippet(): Snippet = Snippet(prefix, name, body, description)
}

/** An entry the loader could not use, with the reason, so the caller can show it instead of failing. */
data class Skipped(val name: String, val reason: String)

/**
 * The result of loading one or more user snippet files. Loading never throws: whatever cannot be read is
 * reported in [skipped] and the rest is usable, so a broken user file cannot take snippet expansion down.
 */
data class SnippetLoad(
    val snippets: List<UserSnippet> = emptyList(),
    val skipped: List<Skipped> = emptyList()
) {
    val ok: Boolean get() = skipped.isEmpty()

    /** Snippets that apply to [language], ready to pass as `extra` to [SnippetEngine.expandAll] or `suggest`. */
    fun extraFor(language: String): List<Snippet> {
        val lang = Snippets.canonicalLanguage(language)
        return snippets
            .filter { it.scope.isEmpty() || it.scope.any { s -> Snippets.canonicalLanguage(s) == lang } }
            .map { it.asSnippet() }
    }
}

/**
 * Reads user snippet files. Accepts the two shapes VS Code uses (an object keyed by snippet name, or an
 * array of snippet objects) and a single snippet object on its own, because people write all three by hand:
 *
 *     { "If main": { "prefix": "ifmain", "body": ["if __name__ == \"__main__\":", "\t${0:main()}"],
 *                    "description": "guard", "scope": "python" } }
 *     [ { "prefix": ["fn", "func"], "body": "function ${1:name}() {\n\t$0\n}" } ]
 *
 * `prefix` may be one string or an array of them, `body` one string or an array of lines, `scope` one
 * comma-separated string or an array. Later entries win over earlier ones with the same prefix, and user
 * snippets win over the built-in library because [SnippetEngine.expandAll] checks its `extra` list first.
 */
object UserSnippets {

    /** Parses snippet file text. Never throws. */
    fun parse(json: String, source: String = "snippets"): SnippetLoad {
        val root = try {
            LspJson.parse(json)
        } catch (e: Exception) {
            return SnippetLoad(skipped = listOf(Skipped(source, "invalid JSON: " + (e.message ?: e.javaClass.simpleName))))
        } catch (e: StackOverflowError) {
            return SnippetLoad(skipped = listOf(Skipped(source, "invalid JSON: nested too deeply")))
        }
        val out = ArrayList<UserSnippet>()
        val skipped = ArrayList<Skipped>()
        when (root) {
            is Map<*, *> ->
                if (root.containsKey("prefix") || root.containsKey("body")) add(root, source, out, skipped)
                else for ((k, v) in root) {
                    val name = k?.toString() ?: "?"
                    if (v is Map<*, *>) add(v, name, out, skipped)
                    else skipped.add(Skipped(name, "not a snippet object"))
                }
            is List<*> -> root.forEachIndexed { i, v ->
                if (v is Map<*, *>) {
                    val label = (v["name"] as? String)?.takeIf { it.isNotBlank() } ?: "snippet ${i + 1}"
                    add(v, label, out, skipped)
                } else skipped.add(Skipped("snippet ${i + 1}", "not a snippet object"))
            }
            else -> skipped.add(Skipped(source, "top level is not an object or an array"))
        }
        return SnippetLoad(out, skipped)
    }

    /** Reads and parses [file]. A missing or unreadable file is an empty load, never an exception. */
    fun load(file: File?, source: String? = null): SnippetLoad {
        if (file == null) return SnippetLoad()
        val name = source ?: file.name
        if (!file.isFile) return SnippetLoad()
        val text = try {
            file.readText()
        } catch (e: Exception) {
            return SnippetLoad(skipped = listOf(Skipped(name, "cannot read: " + (e.message ?: e.javaClass.simpleName))))
        }
        return parse(text, name)
    }

    /** Combines loads in order; a later file wins over an earlier one with the same prefix. */
    fun merge(loads: List<SnippetLoad>): SnippetLoad {
        val out = ArrayList<UserSnippet>()
        val skipped = ArrayList<Skipped>()
        for (l in loads) {
            for (s in l.snippets) {
                out.removeAll { it.prefix == s.prefix }
                out.add(s)
            }
            skipped.addAll(l.skipped)
        }
        return SnippetLoad(out, skipped)
    }

    // ---------------------------------------------------------------- entries

    private fun add(m: Map<*, *>, name: String, out: MutableList<UserSnippet>, skipped: MutableList<Skipped>) {
        val body = when (val b = m["body"]) {
            is String -> b
            is List<*> -> {
                val lines = ArrayList<String>(b.size)
                for ((i, line) in b.withIndex()) {
                    if (line is String) lines.add(line)
                    else { skipped.add(Skipped(name, "body line ${i + 1} is not a string")); return }
                }
                lines.joinToString("\n")
            }
            null -> { skipped.add(Skipped(name, "no body")); return }
            else -> { skipped.add(Skipped(name, "body is not a string or an array")); return }
        }
        if (body.isEmpty()) { skipped.add(Skipped(name, "empty body")); return }

        val prefixes = when (val p = m["prefix"]) {
            is String -> listOf(p)
            is List<*> -> {
                val ps = ArrayList<String>(p.size)
                for (e in p) {
                    if (e is String) ps.add(e)
                    else { skipped.add(Skipped(name, "prefix is not a string or an array of strings")); return }
                }
                ps
            }
            null -> { skipped.add(Skipped(name, "no prefix")); return }
            else -> { skipped.add(Skipped(name, "prefix is not a string or an array of strings")); return }
        }.filter { it.isNotBlank() }
        if (prefixes.isEmpty()) { skipped.add(Skipped(name, "no prefix")); return }

        val scope = when (val s = m["scope"]) {
            is String -> s.split(',').map { it.trim() }.filter { it.isNotEmpty() }
            is List<*> -> s.mapNotNull { it as? String }.map { it.trim() }.filter { it.isNotEmpty() }
            else -> emptyList()
        }
        val description = (m["description"] as? String) ?: ""

        for (prefix in prefixes) {
            out.removeAll { it.prefix == prefix }
            out.add(UserSnippet(prefix, name, body, description, scope))
        }
    }
}
