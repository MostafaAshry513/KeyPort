package app.keyport.ide

/** One definition found in one file. [line] is 0-based, the same base as [Diag] and [Symbol]. */
data class SymbolHit(val name: String, val kind: String, val line: Int)

/**
 * Definitions found by reading a file, for "Go: Symbol in Project".
 *
 * WHY THIS IS NOT THE LANGUAGE SERVER. The server the app installs answers textDocument/documentSymbol for the file it
 * has been sent, one file at a time, and answers workspace/symbol with Method Not Found (measured on python-lsp-server
 * 1.15.0 with jedi 0.19.2). A project-wide jump therefore cannot be a request: it has to be built by reading the files
 * the app already lists, which is what this does, and which works for every language the app can open rather than for
 * Python alone.
 *
 * THE LANGUAGES ARE THE APP'S OWN NAMES. [patterns] is keyed by the name [Syntax.languageName] gives a file, so the
 * caller asks for a language it already knows the app assigns; a language with no patterns here yields nothing and the
 * file is skipped. Nothing in this object decides which files exist or what language they are.
 *
 * WHAT IT DELIBERATELY DOES NOT GUESS. A C or C++ function is only recognised when the line looks like a definition at
 * column 0 with a body, because a looser rule matched calls inside function bodies and put a name in the list that is
 * not a definition. A missed definition costs a user one typed search; an invented one costs them a jump to a line that
 * is not a definition at all, which is worse.
 */
object SymbolIndex {
    private val patterns: Map<String, List<Pair<String, Regex>>> = mapOf(
        "Python" to listOf(
            "class" to Regex("""^\s*class\s+([A-Za-z_]\w*)"""),
            "def" to Regex("""^\s*(?:async\s+)?def\s+([A-Za-z_]\w*)"""),
        ),
        "Kotlin" to listOf(
            "class" to Regex("""^\s*(?:(?:private|internal|public|protected|open|abstract|sealed|data|enum|annotation|value|inline)\s+)*(?:class|interface|object)\s+([A-Za-z_]\w*)"""),
            "fun" to Regex("""^\s*(?:(?:private|internal|public|protected|open|abstract|override|inline|suspend|operator|tailrec|infix|external|actual|expect)\s+)*fun\s+(?:<[^>]*>\s*)?(?:[A-Za-z_][\w.<>?]*\.)?([A-Za-z_]\w*)\s*\("""),
        ),
        "Java" to listOf(
            "class" to Regex("""^\s*(?:(?:public|private|protected|static|final|abstract|sealed|strictfp)\s+)*(?:class|interface|enum|record)\s+([A-Za-z_]\w*)"""),
        ),
        "JavaScript" to listOf(
            "function" to Regex("""^\s*(?:export\s+)?(?:default\s+)?(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)"""),
            "class" to Regex("""^\s*(?:export\s+)?(?:default\s+)?class\s+([A-Za-z_$][\w$]*)"""),
            "function" to Regex("""^\s*(?:export\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s*)?\("""),
        ),
        "TypeScript" to listOf(
            "function" to Regex("""^\s*(?:export\s+)?(?:default\s+)?(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)"""),
            "class" to Regex("""^\s*(?:export\s+)?(?:default\s+)?(?:abstract\s+)?class\s+([A-Za-z_$][\w$]*)"""),
            "type" to Regex("""^\s*(?:export\s+)?(?:interface|type|enum)\s+([A-Za-z_$][\w$]*)"""),
            "function" to Regex("""^\s*(?:export\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s*)?\("""),
        ),
        "Go" to listOf(
            "func" to Regex("""^\s*func\s+(?:\([^)]*\)\s*)?([A-Za-z_]\w*)\s*\("""),
            "type" to Regex("""^\s*type\s+([A-Za-z_]\w*)\s+(?:struct|interface)"""),
        ),
        "Rust" to listOf(
            "fn" to Regex("""^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?(?:unsafe\s+)?(?:const\s+)?fn\s+([A-Za-z_]\w*)"""),
            "type" to Regex("""^\s*(?:pub(?:\([^)]*\))?\s+)?(?:struct|enum|trait|union)\s+([A-Za-z_]\w*)"""),
        ),
        "C" to listOf(
            "type" to Regex("""^\s*(?:typedef\s+)?(?:struct|union|enum)\s+([A-Za-z_]\w*)\s*\{?\s*$"""),
            "function" to Regex("""^(?:static\s+|inline\s+|extern\s+)*[A-Za-z_][\w \t*]*[ \t*]([A-Za-z_]\w*)\s*\([^;]*\)\s*\{?\s*$"""),
        ),
        "C++" to listOf(
            "type" to Regex("""^\s*(?:class|struct|union|enum)\s+([A-Za-z_]\w*)"""),
            "function" to Regex("""^(?:static\s+|inline\s+|virtual\s+|explicit\s+)*[A-Za-z_][\w:<>, \t*&]*[ \t*&]([A-Za-z_]\w*)\s*\([^;]*\)\s*(?:const\s*)?\{?\s*$"""),
        ),
        "Shell" to listOf(
            "function" to Regex("""^\s*(?:function\s+)?([A-Za-z_][\w-]*)\s*\(\)\s*\{?"""),
        ),
        "Markdown" to listOf(
            "heading" to Regex("""^#{1,6}\s+(.+?)\s*$"""),
        ),
    )

    /** The language names this object has patterns for. A file whose language is not in here is not read at all. */
    fun languages(): Set<String> = patterns.keys

    /**
     * Every definition [text] carries in [lang], in file order, one per line at most: the first pattern that matches a
     * line names it, so a Kotlin line that is both a class and a constructor is one symbol and not two.
     */
    fun scan(lang: String, text: String): List<SymbolHit> {
        val pats = patterns[lang] ?: return emptyList()
        val out = ArrayList<SymbolHit>()
        var line = 0
        for (raw in text.lineSequence()) {
            for ((kind, re) in pats) {
                val m = re.find(raw) ?: continue
                val name = m.groupValues[1].trim()
                if (name.isNotEmpty()) { out.add(SymbolHit(name, kind, line)); break }
            }
            line++
        }
        return out
    }
}
