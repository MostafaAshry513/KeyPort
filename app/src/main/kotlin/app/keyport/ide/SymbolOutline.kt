package app.keyport.ide

data class Symbol(val name: String, val kind: String, val line: Int, val level: Int = 0, val detail: String = "")

/** Regex-based outline for languages other than Python (line is 0-based). Heuristic, fast, no parsing. */
object SymbolOutline {
    private class Rule(val kind: String, val re: Regex, val group: Int = 1)

    private val id = "[A-Za-z_$][A-Za-z0-9_$]*"
    private val mods = "(?:(?:public|private|protected|internal|open|abstract|final|static|override|suspend|inline|data|sealed|enum|annotation|companion|tailrec|operator|infix|export|default|async|declare|readonly|pub(?:\\([a-z]+\\))?|unsafe|extern|const|synchronized|native)\\s+)*"

    private val kotlin = listOf(
        Rule("class", Regex("^\\s*$mods(?:class|interface|object)\\s+($id)")),
        Rule("fun", Regex("^\\s*$mods" + "fun\\s+(?:<[^>]*>\\s*)?(?:[A-Za-z0-9_.<>?]+\\.)?($id)\\s*\\(")),
        Rule("val", Regex("^(?:const\\s+)?(?:private\\s+)?(?:val|var)\\s+($id)")),
    )
    private val java = listOf(
        Rule("class", Regex("^\\s*$mods(?:class|interface|enum|record|@interface)\\s+($id)")),
        Rule("method", Regex("^\\s*$mods(?:<[^>]*>\\s*)?[A-Za-z0-9_<>\\[\\],.? ]+\\s+($id)\\s*\\([^;]*$")),
    )
    private val js = listOf(
        Rule("class", Regex("^\\s*$mods(?:class|interface|enum|namespace|type)\\s+($id)")),
        Rule("function", Regex("^\\s*$mods" + "function\\*?\\s+($id)")),
        Rule("function", Regex("^\\s*$mods(?:const|let|var)\\s+($id)\\s*(?::[^=]+)?=\\s*(?:async\\s*)?(?:\\([^)]*\\)|$id)\\s*(?::[^=]+)?=>")),
        Rule("method", Regex("^\\s{2,}(?:(?:public|private|protected|static|async|get|set|readonly)\\s+)*($id)\\s*(?:<[^>]*>)?\\([^)]*\\)\\s*(?::\\s*[^{]+)?\\{\\s*$")),
    )
    private val go = listOf(
        Rule("func", Regex("^func\\s+(?:\\([^)]*\\)\\s*)?($id)")),
        Rule("type", Regex("^type\\s+($id)")),
    )
    private val rust = listOf(
        Rule("fn", Regex("^\\s*$mods" + "fn\\s+($id)")),
        Rule("struct", Regex("^\\s*$mods(?:struct|enum|trait|union|mod|type)\\s+($id)")),
        Rule("impl", Regex("^\\s*(?:unsafe\\s+)?impl(?:<[^>]*>)?\\s+([^{]+?)\\s*(?:where.*)?\\{?\\s*$")),
    )
    private val c = listOf(
        Rule("type", Regex("^\\s*(?:typedef\\s+)?(?:struct|enum|union|class|namespace)\\s+($id)\\s*(?:[:{]|$)")),
        Rule("function", Regex("^(?!\\s*(?:if|for|while|switch|return|else|do|sizeof|case)\\b)[A-Za-z_][A-Za-z0-9_\\s\\*&:<>,]*?[\\s\\*&:]($id)\\s*\\([^;]*$")),
    )
    private val shell = listOf(
        Rule("function", Regex("^\\s*(?:function\\s+)?($id)\\s*\\(\\)\\s*\\{?")),
        Rule("function", Regex("^\\s*function\\s+($id)")),
    )
    private val sql = listOf(
        Rule("create", Regex("^\\s*create\\s+(?:or\\s+replace\\s+)?(?:unique\\s+)?(?:temp(?:orary)?\\s+)?(?:table|view|function|procedure|index|trigger|type|materialized\\s+view)\\s+(?:if\\s+not\\s+exists\\s+)?([\\w.\"`\\[\\]]+)", RegexOption.IGNORE_CASE)),
    )
    private val docker = listOf(Rule("stage", Regex("^\\s*FROM\\s+\\S+(?:\\s+AS\\s+(\\S+))?", RegexOption.IGNORE_CASE)))

    fun languageFor(fileName: String): String? {
        val n = fileName.substringAfterLast('/').lowercase()
        if (n == "dockerfile" || n.startsWith("dockerfile.") || n == "containerfile") return "docker"
        return when (n.substringAfterLast('.', "")) {
            "kt", "kts" -> "kotlin"; "java" -> "java"
            "js", "jsx", "mjs", "cjs", "ts", "tsx", "mts", "cts" -> "js"
            "go" -> "go"; "rs" -> "rust"
            "c", "h", "cc", "cpp", "cxx", "hpp", "hh", "hxx" -> "c"
            "sh", "bash", "zsh" -> "shell"; "sql" -> "sql"
            "py", "pyi", "pyw" -> "python"; "md", "markdown" -> "markdown"; "yaml", "yml" -> "yaml"; "toml" -> "toml"
            else -> null
        }
    }

    fun extract(text: String, fileName: String, maxSymbols: Int = 5000): List<Symbol> {
        val lang = languageFor(fileName) ?: return emptyList()
        val lines = text.split('\n')
        return when (lang) {
            "markdown" -> markdown(lines)
            "python" -> python(lines, maxSymbols)
            "yaml" -> topKeys(lines, "^([A-Za-z0-9_.\"'-]+)\\s*:", "key")
            "toml" -> toml(lines)
            else -> generic(lines, when (lang) {
                "kotlin" -> kotlin; "java" -> java; "js" -> js; "go" -> go; "rust" -> rust
                "c" -> c; "shell" -> shell; "sql" -> sql; else -> docker
            }, lang, maxSymbols)
        }
    }

    private fun generic(lines: List<String>, rules: List<Rule>, lang: String, max: Int): List<Symbol> {
        val out = ArrayList<Symbol>()
        var inBlock = false
        val hashComments = lang == "shell" || lang == "docker"
        val sqlc = lang == "sql"
        for ((i, raw) in lines.withIndex()) {
            val l = raw.trimEnd('\r')
            val t = l.trimStart()
            if (inBlock) { if (t.contains("*/")) inBlock = false; continue }
            if (t.startsWith("/*") && !hashComments) { if (!t.contains("*/")) inBlock = true; continue }
            if (t.startsWith("//") || t.startsWith("*") || (hashComments && t.startsWith("#")) || (sqlc && t.startsWith("--"))) continue
            if (l.length > 400) continue
            for (r in rules) {
                val m = r.re.find(l) ?: continue
                val name = m.groups[r.group]?.value ?: (if (lang == "docker") "stage ${out.size + 1}" else continue)
                if (lang == "java" && r.kind == "method" && name in setOf("if", "for", "while", "switch", "catch", "return", "new", "else", "synchronized")) continue
                val indent = l.length - t.length
                out.add(Symbol(name.trim(), r.kind, i, minOf(indent / 4, 6)))
                break
            }
            if (out.size >= max) break
        }
        return out
    }

    private val pyDef = Regex("^(\\s*)(?:async\\s+)?(def|class)\\s+([A-Za-z_][A-Za-z0-9_]*)")

    /** Python: class/def with nesting by indentation (level = number of enclosing class/def). Skips triple-quoted strings. */
    private fun python(lines: List<String>, max: Int): List<Symbol> {
        val out = ArrayList<Symbol>()
        val stack = ArrayList<Int>() // indents of enclosing defs
        var quote: String? = null
        val q3 = arrayOf("\"\"\"", "'''")
        for ((i, raw) in lines.withIndex()) {
            val l = raw.trimEnd('\r')
            val open = quote
            if (open != null) { if (l.contains(open)) quote = null; continue }
            val t = l.trimStart()
            for (q in q3) {
                val a = t.indexOf(q)
                if (a >= 0 && t.indexOf(q, a + 3) < 0 && (a == 0 || t.contains("= " + q) || t.contains("(" + q))) { quote = q; break }
            }
            if (quote != null) continue
            if (t.isEmpty() || t.startsWith("#")) continue
            val m = pyDef.find(l) ?: continue
            val ind = m.groupValues[1].replace("\t", "    ").length
            while (stack.isNotEmpty() && stack[stack.size - 1] >= ind) stack.removeAt(stack.size - 1)
            out.add(Symbol(m.groupValues[3], if (m.groupValues[2] == "class") "class" else if (stack.isEmpty()) "def" else "method", i, stack.size))
            stack.add(ind)
            if (out.size >= max) break
        }
        return out
    }

    private fun markdown(lines: List<String>): List<Symbol> {
        val out = ArrayList<Symbol>(); var fence = false
        val re = Regex("^(#{1,6})\\s+(.+?)\\s*#*\\s*$")
        for ((i, l) in lines.withIndex()) {
            if (l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")) { fence = !fence; continue }
            if (fence) continue
            re.find(l)?.let { out.add(Symbol(it.groupValues[2], "heading", i, it.groupValues[1].length - 1)) }
        }
        return out
    }

    private fun topKeys(lines: List<String>, re: String, kind: String): List<Symbol> {
        val r = Regex(re)
        return lines.mapIndexedNotNull { i, l -> if (l.startsWith("#")) null else r.find(l)?.let { Symbol(it.groupValues[1].trim('"', '\''), kind, i) } }
    }

    private fun toml(lines: List<String>): List<Symbol> {
        val r = Regex("^\\s*\\[{1,2}\\s*([^\\]]+?)\\s*\\]{1,2}\\s*(?:#.*)?$")
        return lines.mapIndexedNotNull { i, l -> r.find(l)?.let { Symbol(it.groupValues[1], "table", i, it.groupValues[1].count { c -> c == '.' }.coerceAtMost(6)) } }
    }
}
