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

    /**
     * The command that runs [path] in the LOCAL shell, or null when this device carries no interpreter for it.
     *
     * [runner] is not a template for this one. It answers "bash" for a shell script because it is written for the
     * server, and bash is neither in the bundled BusyBox (353 applets, none of them bash) nor on a stock Android -
     * so a local run has to name the shell that is actually there, which is the ash the app ships. Everything else
     * in [runner]'s list - python3, node, npx, go, ruby, php, lua - is absent from the device for the same reason,
     * and a command naming one of them would fail in the terminal with "not found" instead of saying why.
     */
    fun localRunner(path: String): String? = when (path.substringAfterLast('.', "").lowercase()) {
        "sh", "bash" -> "sh " + shellQuote(path)
        else -> null
    }

    /** What to tell the user when [localRunner] has nothing for this file: the interpreter the device does not carry. */
    fun localRunnerWhy(path: String): String {
        val needs = when (path.substringAfterLast('.', "").lowercase()) {
            "py" -> "python3"
            "js", "mjs", "cjs" -> "node"
            "ts" -> "npx"
            "go" -> "go"
            "rb" -> "ruby"
            "php" -> "php"
            "lua" -> "lua"
            else -> return "No local runner for this file: only shell scripts run on the device"
        }
        return "No $needs on this device: only shell scripts run here, other files run on the server"
    }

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

    private val pyFile = Regex("""File "([^"]+)", line (\d+)""")
    private val generic = Regex("""((?:[A-Za-z]:)?[\w.~/\\+-]*[\w-]\.[A-Za-z][A-Za-z0-9]{0,5}):(\d+)(?::(\d+))?""")
    private val tsParen = Regex("""([\w.~/\\+-]+\.[A-Za-z][A-Za-z0-9]{0,5})\((\d+),(\d+)\)""")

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
