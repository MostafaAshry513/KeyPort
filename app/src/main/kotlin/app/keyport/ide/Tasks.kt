package app.keyport.ide

/** A runnable task from tasks.json. */
data class TaskDef(val label: String, val command: String, val cwd: String = ".")

/** A file:line location found in terminal output. */
data class ErrLoc(val path: String, val line: Int, val col: Int, val text: String)

/** Pure helpers for R10: task parsing, run-current-file commands and terminal error links. No Android types. */
object Tasks {
    class Parsed(val tasks: List<TaskDef>, val issues: List<String>)

    /** tasks.json is an array of {"label": "...", "command": "...", "cwd": "."}. */
    fun parse(json: String?): Parsed {
        if (json.isNullOrBlank()) return Parsed(emptyList(), emptyList())
        val root = try { MiniJson.parse(json) } catch (e: MiniJson.JsonError) { return Parsed(emptyList(), listOf("invalid JSON: ${e.message}")) }
        if (root !is List<*>) return Parsed(emptyList(), listOf("tasks root must be an array"))
        val out = ArrayList<TaskDef>()
        val issues = ArrayList<String>()
        root.forEachIndexed { i, e ->
            val m = e as? Map<*, *>
            val label = m?.get("label") as? String
            val cmd = m?.get("command") as? String
            if (label.isNullOrBlank() || cmd.isNullOrBlank()) { issues.add("entry ${i + 1}: needs string 'label' and 'command'"); return@forEachIndexed }
            out.add(TaskDef(label, cmd, (m["cwd"] as? String)?.ifBlank { null } ?: "."))
        }
        return Parsed(out, issues)
    }

    fun shellQuote(s: String) = "'" + s.replace("'", "'\\''") + "'"

    /** Absolute directory for a task: "." is the project folder, a relative path is joined to it. */
    fun resolveCwd(projectDir: String, cwd: String): String = when {
        cwd == "." || cwd.isEmpty() -> projectDir
        cwd.startsWith("/") -> cwd
        else -> projectDir.trimEnd('/') + "/" + cwd.removePrefix("./")
    }

    /** ${file} ${fileDir} ${fileBasename} ${cwd} for the current file (blank when none). */
    fun expand(cmd: String, file: String?, cwd: String): String {
        val f = file ?: ""
        return cmd.replace("\${file}", f).replace("\${fileDir}", f.substringBeforeLast('/', "")).replace("\${fileBasename}", f.substringAfterLast('/')).replace("\${cwd}", cwd)
    }

    fun cdTarget(dir: String): String = when {
        dir == "~" -> "~"
        dir.startsWith("~/") -> "\"\$HOME\"/" + shellQuote(dir.substring(2))
        else -> shellQuote(dir)
    }

    fun fullCommand(cwdAbs: String, command: String) = "cd ${cdTarget(cwdAbs)} && $command"

    private val tlds = setOf("com", "org", "net", "io", "dev", "edu", "gov", "co", "me", "app", "ai", "eg", "uk", "de", "ru", "cn")

    /** Command to run a file by extension, or null when unknown. [path] must already be absolute. */
    fun runner(path: String): String? {
        val q = shellQuote(path)
        return when (path.substringAfterLast('.', "").lowercase()) {
            "py" -> "python3 -u $q"
            "js", "mjs", "cjs" -> "node $q"
            "sh", "bash" -> "bash $q"
            "go" -> "go run $q"
            "rb" -> "ruby $q"
            "ts" -> "npx --yes tsx $q"
            "pl" -> "perl $q"
            "php" -> "php $q"
            "lua" -> "lua $q"
            else -> null
        }
    }

    /**
     * Name of the server copy of a local tab: the first eight characters of the tab id keep it unique,
     * and the file name is kept as written. A non-Latin name used to become underscores, which also
     * destroyed a non-Latin extension, and [runner] then saw "_" instead of the real extension.
     */
    fun remoteRunName(hotId: String, name: String): String =
        hotId.take(8) + "_" + name.replace(Regex("[^\\p{L}\\p{N}._-]"), "_")

    /** What a shebang line may name as the interpreter, so a file cannot put a shell command in one. */
    private val shebangInterpreter = Regex("[A-Za-z0-9_./+-]+")
    private val shebangArg = Regex("[A-Za-z0-9_.,:=/@%+-]+")
    private val envAssignment = Regex("[A-Za-z_][A-Za-z0-9_]*=.*")

    /**
     * Runner for a file whose extension is not in [runner]'s map: the interpreter its own first line
     * names. `#!/usr/bin/env python3 -u` and `#!/usr/local/bin/ruby -w` both work, and the result has
     * the same shape [runner] returns, so the caller does not care which one produced it.
     *
     * Null when the first line is not a shebang, or names something that is not safe to put in a shell
     * command: the caller refuses rather than guessing an interpreter. An interpreter named here but
     * missing on the machine is not checked, because the shell says so when it tries to run it.
     */
    fun runnerFromShebang(firstLine: String?, path: String): String? {
        val line = firstLine?.trimEnd() ?: return null
        if (!line.startsWith("#!")) return null
        var toks = line.removePrefix("#!").trim().split(' ', '\t').filter { it.isNotEmpty() }
        if (toks.isEmpty()) return null
        // /usr/bin/env: skip its options (-S, -i, --, ...) and any VAR=value before the interpreter.
        if (toks[0].substringAfterLast('/') == "env") {
            var i = 1
            while (i < toks.size && (toks[i].startsWith("-") || envAssignment.matches(toks[i]))) i++
            toks = toks.drop(i)
        }
        if (toks.isEmpty()) return null
        if (!shebangInterpreter.matches(toks[0])) return null
        if (toks.drop(1).any { !shebangArg.matches(it) }) return null
        return toks.joinToString(" ") + " " + shellQuote(path)
    }

    /**
     * Why a file cannot be run. The extension is the part the user can act on, so the message names it
     * instead of the file name, and points at the one place a missing runner can be added.
     */
    fun noRunnerMessage(name: String): String {
        val ext = if (name.contains('.')) name.substringAfterLast('.').lowercase() else ""
        return if (ext.isEmpty()) "No runner for a file with no extension. Add a task in tasks.json"
        else "No runner for .$ext. Add a task in tasks.json"
    }

    private val pyFile = Regex("""File "([^"]+)", line (\d+)""")
    // \w is ASCII in Java unless UNICODE_CHARACTER_CLASS is set, and a path in a compiler message can
    // be Arabic: تقرير.py:12:5 has to become a link like any other path.
    private val generic = Regex("""((?:[A-Za-z]:)?[\p{L}\p{N}_.~/\\+-]*[\p{L}\p{N}_-]\.[\p{L}][\p{L}\p{N}]{0,5}):(\d+)(?::(\d+))?""")
    private val tsParen = Regex("""([\p{L}\p{N}_.~/\\+-]+\.[\p{L}][\p{L}\p{N}]{0,5})\((\d+),(\d+)\)""")

    /** The whitespace-delimited token of [line] around [start]..[end], so a match inside a URL can be told from a path. */
    private fun tokenOf(line: String, start: Int, end: Int): String {
        var a = start
        while (a > 0 && !line[a - 1].isWhitespace()) a--
        var b = end
        while (b < line.length && !line[b].isWhitespace()) b++
        return line.substring(a, b)
    }

    /** Locations in [lines] (given top to bottom). Result is newest first, without duplicates. */
    fun errorLocations(lines: List<String>, max: Int = 40): List<ErrLoc> {
        val out = ArrayList<ErrLoc>()
        val seen = HashSet<String>()
        fun add(p: String, l: Int, c: Int, text: String) {
            if (l <= 0) return
            if (seen.add("$p:$l:$c")) out.add(ErrLoc(p, l, c, text.trim().take(100)))
        }
        for (raw in lines.asReversed()) {
            if (out.size >= max) break
            val line = raw.trimEnd()
            if (line.isBlank()) continue
            pyFile.find(line)?.let { add(it.groupValues[1], it.groupValues[2].toIntOrNull() ?: 0, 0, line) }
            tsParen.findAll(line).forEach { add(it.groupValues[1], it.groupValues[2].toIntOrNull() ?: 0, it.groupValues[3].toIntOrNull() ?: 0, line) }
            for (m in generic.findAll(line)) {
                val before = line.substring(0, m.range.first)
                if (before.endsWith("//") || before.endsWith("@")) continue
                // A URL is not a file location. https://example.com:80 used to come out as
                // s://example.com:80, because the drive-letter prefix ate the "s:" of "https:".
                if (tokenOf(line, m.range.first, m.range.last + 1).contains("://")) continue
                val p = m.groupValues[1]
                if (p.startsWith("http") || p.count { it == '.' } > 0 && !p.contains('/') && p.matches(Regex("""\d+\.\d+.*"""))) continue
                if (!p.contains('/') && p.substringAfterLast('.').lowercase() in tlds && m.groupValues[3].isEmpty() && (m.groupValues[2].toIntOrNull() ?: 0) > 31) continue
                add(p, m.groupValues[2].toIntOrNull() ?: 0, m.groupValues[3].toIntOrNull() ?: 0, line)
            }
        }
        return out
    }

    /** Absolute server path for an error path printed relative to [cwd]. */
    fun resolveErrPath(p: String, cwd: String): String {
        val c = p.removePrefix("./")
        return if (c.startsWith("/")) c else cwd.trimEnd('/') + "/" + c
    }
}
