package app.keyport.ide

/**
 * One outline entry. There is no `detail` field: one existed, nothing ever set it and nothing ever read it - fifteen
 * constructions in the tree and not one passed it - so it was a slot that looked like it carried something to the
 * breadcrumb and carried nothing. A field a caller believes reaches the UI and does not is the same defect as a limit
 * that is only honoured on one path, which is the one this file was fixed for.
 */
data class Symbol(val name: String, val kind: String, val line: Int, val level: Int = 0)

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

    /**
     * RUBY, NOW THAT THE GRAMMAR SHIPS. languageFor had no "rb" case, so a .rb file had no outline and no breadcrumb
     * while the same tree coloured it and Ctrl+/ commented it: the language became real in the extension table, the
     * grammar index and the comment table, and not here. `def self.x` keeps the name the reader is looking for, and
     * `?`/`!`/`=` are part of a Ruby method's name, not punctuation after it.
     */
    private val ruby = listOf(
        Rule("class", Regex("^\\s*class\\s+([A-Z][A-Za-z0-9_:]*)")),
        Rule("module", Regex("^\\s*module\\s+([A-Z][A-Za-z0-9_:]*)")),
        Rule("def", Regex("^\\s*def\\s+(?:self\\.)?([A-Za-z_][A-Za-z0-9_]*[?!=]?)")),
    )

    /**
     * LUA, IN THE SAME CHANGE AS ITS GRAMMAR. Ruby and Groovy each became real in the extension table, the grammar
     * index and the comment table first, and this file learned them afterwards - so a .rb or .gradle file was coloured,
     * named in the status line, commentable with Ctrl+/, and had an empty breadcrumb. Lua arrives here with all four at
     * once. A Lua name is a function, in the three spellings the language allows, and a `--` comment is not one.
     */
    private val lua = listOf(
        Rule("function", Regex("^\\s*local\\s+function\\s+([A-Za-z_][A-Za-z0-9_.:]*)")),
        Rule("function", Regex("^\\s*function\\s+([A-Za-z_][A-Za-z0-9_.:]*)")),
        Rule("function", Regex("^\\s*([A-Za-z_][A-Za-z0-9_.:]*)\\s*=\\s*function\\b")),
    )

    /**
     * GROOVY, WHICH IS WHAT A build.gradle FILE IS. The language became real in three tables tonight - the extension
     * table, the grammar index and the comment table - and not in this one, which is the state Ruby was in before this
     * file learned "rb": coloured, named in the status line, Ctrl+/ working, and Alt+O showing nothing. A Gradle build
     * file's outline is its tasks and the classes beside them, so `task clean(type: Delete) {` is a symbol and
     * `dependencies {` is not: a configuration block is not a name a reader navigates to.
     */
    private val groovy = listOf(
        Rule("class", Regex("^\\s*(?:(?:public|protected|private|abstract|final|static)\\s+)*(?:class|interface|trait|enum)\\s+($id)")),
        Rule("task", Regex("^\\s*task\\s+($id)")),
        Rule("def", Regex("^\\s*(?:(?:public|protected|private|static|final|synchronized)\\s+)*def\\s+($id)\\s*\\(")),
    )

    /**
     * A MAKEFILE IS NAVIGATED BY ITS TARGETS. `build: clean` is the name a reader jumps to, and the lines around it -
     * variable assignments, `.PHONY`, comments - are not symbols. The lookahead keeps `VAR = value` out: an assignment
     * with a colon in it (`PATH := $(PATH):/opt/bin`) is a variable, not a target, and the grammar's own scope is what
     * says the file is a Makefile in the first place.
     */
    private val make = listOf(
        Rule("target", Regex("^([A-Za-z0-9_][A-Za-z0-9_.\\-/]*)\\s*:(?!=)")),
    )

    /**
     * PHP, for the same reason. Its `#` is NOT a comment here: `#[Attribute]` is PHP 8 code that starts a line, and
     * skipping those lines the way the shell's `#` is skipped would hide the class under an attribute. `function &name`
     * is a function returning by reference and the name is still the name, and a namespace is a symbol because it is
     * the first thing a reader of a PHP file looks for.
     */
    private val php = listOf(
        Rule("class", Regex("^\\s*(?:(?:abstract|final)\\s+)*(?:class|interface|trait|enum)\\s+($id)")),
        Rule("function", Regex("^\\s*(?:(?:public|protected|private|static|final|abstract)\\s+)*function\\s+&?\\s*($id)\\s*\\(")),
        Rule("namespace", Regex("^\\s*namespace\\s+([A-Za-z_\\\\][A-Za-z0-9_\\\\]*)")),
    )

    /**
     * WHAT A SCOPE THAT CAME FROM A NAME RULE GETS, FOR EVERY SCOPE THAT RULE CAN PRODUCE.
     *
     * This was a `when` with an `else -> null`, and the else is what made the gap invisible: a name rule that produced a
     * scope the when did not list was coloured, named in the status line, and had an empty breadcrumb - the state this
     * file was written to end, arriving from the other table. A map is total by construction, and the test walks
     * ConfigNames.scopes() against its keys, so the next name rule fails a test instead of failing on a device.
     *
     * A NULL VALUE IS A DECISION, NOT AN OMISSION: an ignore file is a list of globs and has no name in it to jump to.
     */
    private val NAME_SCOPE_OUTLINE: Map<String, String?> = mapOf(
        "source.dockerfile" to "docker",
        "source.shell" to "shell",
        "source.json" to "json",
        "source.toml" to "ini",
        "source.makefile" to "make",
        "source.ruby" to "ruby",
        "source.ignore" to null,
    )

    /** The answer a name-derived scope gets, for the test that walks ConfigNames.scopes() against it. */
    internal fun nameScopeOutline(): Map<String, String?> = NAME_SCOPE_OUTLINE

    fun languageFor(fileName: String): String? {
        val raw = fileName.substringAfterLast('/')
        val n = raw.lowercase()
        // A DOTENV FILE'S ENVIRONMENT IS NOT ITS EXTENSION. `.env.production.local` ends in ".local" and `.env.local`
        // in ".local" too, so the extension switch below answered nothing for the files the colouring now treats as
        // shell: the same file was coloured and had no outline, which is the state the Ruby grammar was in before
        // this file learned "rb". The name rule is asked here rather than copied, so the two cannot drift.
        // A DOTENV FILE IS ASKED FIRST, because ConfigNames answers source.shell for ".env" and a shell outline would
        // list nothing in a file of assignments: the env outline is the ini one, which lists the keys.
        val folded = raw.lowercase()
        if (folded == ".env" || DotenvName.scope(folded) != null) return "env"
        // THE COLOURING AND THE OUTLINE ASK THE SAME NAME RULE. ConfigNames is what Syntax.scopeFor uses, so a file the
        // app colours because of its whole name gets an outline here instead of a breadcrumb with no symbols: measured
        // before this line, cargo.lock and .BASHRC and .ENV.LOCAL were coloured and answered null from languageFor.
        ConfigNames.scope(raw)?.let { s -> return NAME_SCOPE_OUTLINE[s] }
        if (n == "dockerfile" || n.startsWith("dockerfile.") || n == "containerfile") return "docker"
        return when (n.substringAfterLast('.', "")) {
            "kt", "kts" -> "kotlin"; "java" -> "java"
            "js", "jsx", "mjs", "cjs", "ts", "tsx", "mts", "cts" -> "js"
            "go" -> "go"; "rs" -> "rust"
            // AN EXTENSION THE COLOURING KNOWS IS AN EXTENSION WITH AN OUTLINE. Every name below is one Syntax.scopeFor
            // already answers a grammar for, and each of these was coloured with a language the status line names while
            // languageFor answered null: a .pyx or .pxd file (Python, per the extension table), a .svg (XML) and a .ino
            // (C++) were the four left in the state .rb was in before this file learned it - coloured, named, and with
            // an empty breadcrumb. Measured before this line: setup.pyx, api.pxd, logo.svg and sketch.ino all answered
            // null here while Syntax resolved source.python, source.python, text.xml and source.cpp.
            "c", "h", "cc", "cpp", "cxx", "c++", "hpp", "hh", "hxx", "h++", "ino" -> "c"
            "sh", "bash", "zsh" -> "shell"; "sql" -> "sql"
            "py", "pyi", "pyw", "pxd", "pyx" -> "python"; "rb" -> "ruby"
            "md", "markdown" -> "markdown"; "yaml", "yml" -> "yaml"; "toml" -> "toml"
            "ini", "cfg", "conf", "env", "service" -> "ini"
            "json", "jsonc" -> "json"
            "groovy", "gradle", "gvy" -> "groovy"
            "lua" -> "lua"
            "php", "phtml" -> "php"
            "makefile", "gnumakefile", "mk", "make" -> "make"
            // A .dockerfile IS A DOCKERFILE WITH A SUFFIX, and it was the one extension the colouring knew that this
            // switch did not: app.dockerfile resolves to source.dockerfile in the extension table and had no outline.
            "dockerfile" -> "docker"
            "css", "scss", "less" -> "css"
            "html", "htm" -> "html"
            "xml", "svg" -> "xml"
            else -> null
        }
    }

    /**
     * EVERY LANGUAGE ID THIS OBJECT CAN OUTLINE. The dispatch below is a `when` and cannot be walked, so the ids are
     * written out for the coverage test to hold in both directions: every id [languageFor] returns has to be here, and
     * every id here has to be one a file the editor can colour actually asks for. A branch added without a line reds on
     * the first half; a line left behind after a branch is deleted reds on the second.
     */
    private val LANGUAGES: Set<String> = setOf(
        "markdown", "python", "yaml", "toml", "ini", "env", "json",
        "groovy", "php", "make", "css", "html", "xml",
        "kotlin", "java", "js", "go", "rust", "c", "shell", "sql", "ruby", "docker", "lua",
    )

    /** Every language id [extract] dispatches on, for the coverage test. */
    fun languages(): Set<String> = LANGUAGES

    /**
     * THE PLAIN-TEXT DEFAULT, NAMED: a file whose language this object does not know gets NO SYMBOLS.
     *
     * That is what an editor shows for a language it does not have - a breadcrumb with nothing in it - and it is the
     * honest answer, because the alternative is borrowing another language's rules. This dispatch used to end
     * `else -> docker`, so an unknown id was outlined with a DOCKERFILE's rules: a breadcrumb that reads as an answer
     * about a file it never read. Nothing about that looks wrong on screen, which is why it survived.
     *
     * MEASURED ON THIS TREE (2026-12-29): of the 100 files the editor can open - 62 extensions from the colouring's own
     * two tables and 38 recognised names - ZERO land on an unknown id. The only four with no outline are the ignore
     * files, and that is a decision recorded in NAME_SCOPE_OUTLINE, not a fallback: a .gitignore is a list of globs with
     * no name in it to jump to. SymbolOutlineCoverageTest pins both the number and the four, so a fifth file arriving
     * here is a red rather than a quieter breadcrumb.
     */
    fun extract(text: String, fileName: String, maxSymbols: Int = 5000): List<Symbol> {
        // no language, no symbols: plain text, never another language's rules
        val lang = languageFor(fileName) ?: return emptyList()
        val lines = text.split('\n')
        // THE CAP APPLIES TO EVERY LANGUAGE, NOT ONLY PYTHON. Every branch but python() built the whole list and returned
        // it, so a generated JSON file or a 500 KB stylesheet produced tens of thousands of symbols on a phone while the
        // parameter that exists to stop exactly that was ignored - and a caller reading the signature had no way to know
        // the limit was a Python-only promise. The cap is applied once, here, so a new branch cannot forget it.
        val all = when (lang) {
            "markdown" -> markdown(lines)
            "python" -> return python(lines, maxSymbols)
            "yaml" -> topKeys(lines, "^([A-Za-z0-9_.\"'-]+)\\s*:", "key")
            "toml" -> toml(lines)
            "ini", "env" -> ini(lines)
            "json" -> json(lines)
            "groovy" -> generic(lines, groovy, "groovy", maxSymbols)
            "lua" -> generic(lines, lua, "lua", maxSymbols)
            "php" -> generic(lines, php, "php", maxSymbols)
            "make" -> generic(lines, make, "make", maxSymbols)
            "css" -> css(lines)
            "html", "xml" -> markup(lines)
            else -> generic(lines, when (lang) {
                "kotlin" -> kotlin; "java" -> java; "js" -> js; "go" -> go; "rust" -> rust
                "c" -> c; "shell" -> shell; "sql" -> sql; "ruby" -> ruby
                // DOCKER IS NAMED HERE; IT IS NOT THE DEFAULT. This branch used to end `else -> docker`, so an id the
                // dispatch did not know was outlined with a DOCKERFILE's rules: a breadcrumb that looks like an answer
                // about a file it never read, which is worse than an empty one because nothing about it looks wrong.
                // An unknown id produces no symbols now, and [languages] is the set the coverage test holds every id
                // [languageFor] can return against, so an id with no branch is a red instead of a Dockerfile. Nothing
                // is only safe BECAUSE of that walk: without it this would swap a loud wrong answer for a silent one.
                "docker" -> docker
                else -> emptyList()
            }, lang, maxSymbols)
        }
        return if (all.size > maxSymbols) all.subList(0, maxSymbols).toList() else all
    }

    private fun generic(lines: List<String>, rules: List<Rule>, lang: String, max: Int): List<Symbol> {
        val out = ArrayList<Symbol>()
        var inBlock = false
        // RUBY'S # IS A COMMENT LIKE THE SHELL'S: without this a commented-out `# def old_helper` became a symbol
        // A MAKEFILE'S # IS A COMMENT TOO, and a commented-out target is not a symbol the reader can jump to.
        val hashComments = lang == "shell" || lang == "docker" || lang == "ruby" || lang == "make"
        // =begin ... =end is Ruby's other comment, and the only one that is not a line prefix
        val rubyDoc = lang == "ruby"
        // LUA'S COMMENT IS `--` TOO, and a commented-out function is not a symbol a reader can jump to.
        val sqlc = lang == "sql" || lang == "lua"
        for ((i, raw) in lines.withIndex()) {
            val l = raw.trimEnd('\r')
            val t = l.trimStart()
            if (inBlock) { if (t.contains("*/") || (rubyDoc && t.startsWith("=end"))) inBlock = false; continue }
            if (t.startsWith("/*") && !hashComments) { if (!t.contains("*/")) inBlock = true; continue }
            if (t.startsWith("//") || t.startsWith("*") || (hashComments && t.startsWith("#")) || (sqlc && t.startsWith("--"))) continue
            if (rubyDoc && t.startsWith("=begin")) { inBlock = true; continue }
            if (l.length > 400) continue
            for (r in rules) {
                val m = r.re.find(l) ?: continue
                val name = m.groups[r.group]?.value ?: (if (lang == "docker") "stage ${out.size + 1}" else continue)
                if (lang == "java" && r.kind == "method" && name in setOf("if", "for", "while", "switch", "catch", "return", "new", "else", "synchronized")) continue
                val indent = l.length - t.length
                // RUBY INDENTS BY TWO. A four-space step collapsed a method inside a class inside a module to level 0,
                // so the outline showed a flat list for the language whose nesting is the point.
                // RUBY AND LUA INDENT BY TWO. A four-space step collapses a nested function to level 0 in the
                // language whose nesting is the point; a Lua file written with four spaces over-indents instead, which
                // is the cheaper of the two errors because the order and the names are still right.
                val step = if (lang == "ruby" || lang == "lua") 2 else 4
                out.add(Symbol(name.trim(), r.kind, i, minOf(indent / step, 6)))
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

    /**
     * INI AND DOTENV: sections and the keys under them, in file order.
     *
     * These files are coloured as TOML (see Syntax.scopeFor) because INI is TOML's ancestor and a dotenv file is
     * assignments with # comments - but the TOML outline lists only [tables], and a dotenv file has none, so the
     * breadcrumb for the one file a deploy's values live in was empty. The keys are what a reader is looking for, and
     * in an INI file the sections are too; `;` comments are INI's as well as `#`, and a commented key is not a symbol.
     */
    private fun ini(lines: List<String>): List<Symbol> {
        val sec = Regex("^\\s*\\[{1,2}\\s*([^\\]]+?)\\s*\\]{1,2}\\s*$")
        val key = Regex("^\\s*([A-Za-z_][A-Za-z0-9_.]*)\\s*=")
        return lines.mapIndexedNotNull { i, l ->
            val t = l.trimStart()
            if (t.startsWith("#") || t.startsWith(";")) null
            else sec.find(l)?.let { Symbol(it.groupValues[1], "table", i, 0) }
                ?: key.find(l)?.let { Symbol(it.groupValues[1], "key", i, 1) }
        }
    }

    /**
     * JSON: the keys, in file order, nested by their indentation.
     *
     * A .json file had no outline at all while every other config format in the tree had one, and a package.json or a
     * settings file is navigated by its keys - the breadcrumb for the one file a project's scripts live in was empty.
     * Only keys are listed, never values, and a key that shares its line with an object (`"scripts": {"build": "x"}`)
     * contributes only itself: this is a line-shaped heuristic like every other rule here, and a minified file has no
     * outline worth reading in any editor.
     */
    private fun json(lines: List<String>): List<Symbol> {
        val key = Regex("^\\s*\"((?:[^\"\\\\]|\\\\.)+)\"\\s*:")
        val hits = lines.mapIndexedNotNull { i, l ->
            key.find(l)?.let { m ->
                val lead = l.takeWhile { c -> c == ' ' || c == '\t' }
                Triple(m.groupValues[1], i, lead.count { c -> c == ' ' } + 2 * lead.count { c -> c == '\t' })
            }
        }
        // THE LEVEL IS THE RANK OF THE INDENTATION, not the indentation divided by a guess. Every key of a JSON object
        // sits one step in from the brace that opens it, so a two-space file would put every top-level key at level 1
        // and a four-space file would put a nested key at 2 where a two-space file puts it at 1 - the outline would be
        // wrong about the shape of the file for one of the two widths. Ranking the distinct indents the file actually
        // uses gives the same nesting whatever the width, and makes the shallowest key level 0.
        val ranks = hits.map { it.third }.distinct().sorted().withIndex().associate { (i, v) -> v to i }
        return hits.map { Symbol(it.first, "key", it.second, (ranks[it.third] ?: 0).coerceAtMost(6)) }
    }

    /**
     * CSS: the selectors, which is the only thing a stylesheet is navigated by.
     *
     * A .css file was coloured and had no outline, and it is one of the three languages left in that state (the other
     * two are HTML and XML, which are markup rather than selectors and are not this rule's business). A selector is a
     * line that ends in `{`; an at-rule (`@media`, `@font-face`) is a container rather than a selector and is skipped,
     * and so is a declaration, which ends in `;`.
     */
    private fun css(lines: List<String>): List<Symbol> {
        val sel = Regex("^\\s*([^{};@][^{}]*?)\\s*\\{\\s*$")
        return lines.mapIndexedNotNull { i, l ->
            sel.find(l)?.let { Symbol(it.groupValues[1].trim(), "selector", i) }
        }
    }

    /**
     * HTML AND XML: the elements that open a line, nested by the indentation the file actually uses.
     *
     * These were the last two languages the app colours with no breadcrumb. A closing tag, a comment and a doctype are
     * not elements and are skipped; an attribute is not read, because the element is what a reader navigates a document
     * by and a page whose every <div> carries a class would otherwise list attributes as symbols.
     */
    private fun markup(lines: List<String>): List<Symbol> {
        val tag = Regex("^\\s*<([A-Za-z][A-Za-z0-9:_-]*)")
        val hits = lines.mapIndexedNotNull { i, l ->
            val t = l.trimStart()
            if (t.startsWith("</") || t.startsWith("<!") || t.startsWith("<?")) return@mapIndexedNotNull null
            tag.find(l)?.let { m ->
                val lead = l.takeWhile { c -> c == ' ' || c == '\t' }
                Triple(m.groupValues[1], i, lead.count { c -> c == ' ' } + 2 * lead.count { c -> c == '\t' })
            }
        }
        val ranks = hits.map { it.third }.distinct().sorted().withIndex().associate { (i, v) -> v to i }
        return hits.map { Symbol(it.first, "element", it.second, (ranks[it.third] ?: 0).coerceAtMost(6)) }
    }

    private fun toml(lines: List<String>): List<Symbol> {
        val r = Regex("^\\s*\\[{1,2}\\s*([^\\]]+?)\\s*\\]{1,2}\\s*(?:#.*)?$")
        return lines.mapIndexedNotNull { i, l -> r.find(l)?.let { Symbol(it.groupValues[1], "table", i, it.groupValues[1].count { c -> c == '.' }.coerceAtMost(6)) } }
    }
}
