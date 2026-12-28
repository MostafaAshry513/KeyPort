package app.keyport.ide

/*
 * Settings store + keybindings + dispatcher. Pure Kotlin/JVM (no Android, no org.json).
 *
 *   val store = SettingsStore(); store.loadJson(text); store.update { it.copy(tabSize = 2) }
 *   val km = Keymap.load(userJson)            // defaults + user overrides
 *   km.conflicts                              // list of Conflict
 *   val d = KeymapDispatcher(km); d.dispatch(KeyInput("p", ctrl = true))  // -> DispatchResult
 */

// ------------------------------------------------------------------ tiny JSON

object MiniJson {
    class JsonError(msg: String) : Exception(msg)
    const val MAX_DEPTH = 64

    fun parse(s: String): Any? {
        val p = P(s)
        try {
            p.ws()
            val v = p.value()
            p.ws()
            if (p.i != s.length) throw JsonError("trailing data at ${p.i}")
            return v
        } catch (e: StackOverflowError) {
            throw JsonError("nested too deep")
        }
    }

    private class P(val s: String) {
        var i = 0
        var depth = 0
        fun ws() {
            while (i < s.length) {
                if (s[i].isWhitespace()) i++
                else if (s.startsWith("//", i)) { while (i < s.length && s[i] != '\n') i++ } // allow comments
                else if (s.startsWith("/*", i)) {
                    val end = s.indexOf("*/", i + 2)
                    if (end < 0) throw JsonError("unterminated /* comment")
                    i = end + 2
                }
                else break
            }
        }
        fun value(): Any? {
            if (i >= s.length) throw JsonError("unexpected end")
            if (++depth > MAX_DEPTH) throw JsonError("nested deeper than $MAX_DEPTH levels")
            try { return valueInner() } finally { depth-- }
        }
        private fun valueInner(): Any? {
            return when (val c = s[i]) {
                '{' -> obj()
                '[' -> arr()
                '"' -> str()
                't' -> lit("true", true)
                'f' -> lit("false", false)
                'n' -> lit("null", null)
                else -> if (c == '-' || c.isDigit()) num() else throw JsonError("unexpected '$c' at $i")
            }
        }
        fun lit(w: String, v: Any?): Any? {
            if (!s.startsWith(w, i)) throw JsonError("bad literal at $i")
            i += w.length; return v
        }
        fun num(): Any {
            val st = i
            if (s[i] == '-') i++
            while (i < s.length && (s[i].isDigit() || s[i] in ".eE+-")) i++
            val t = s.substring(st, i)
            return t.toLongOrNull() ?: t.toDoubleOrNull() ?: throw JsonError("bad number '$t'")
        }
        fun str(): String {
            i++
            val sb = StringBuilder()
            while (true) {
                if (i >= s.length) throw JsonError("unterminated string")
                val c = s[i++]
                if (c == '"') break
                if (c == '\\') {
                    if (i >= s.length) throw JsonError("bad escape")
                    when (val e = s[i++]) {
                        'n' -> sb.append('\n'); 't' -> sb.append('\t'); 'r' -> sb.append('\r')
                        'b' -> sb.append('\b'); 'f' -> sb.append('\u000c')
                        'u' -> {
                            if (i + 4 > s.length) throw JsonError("bad \\u")
                            sb.append(s.substring(i, i + 4).toIntOrNull(16)?.toChar() ?: throw JsonError("bad \\u"))
                            i += 4
                        }
                        '"', '\\', '/' -> sb.append(e)
                        else -> throw JsonError("bad escape \\$e")
                    }
                } else sb.append(c)
            }
            return sb.toString()
        }
        fun arr(): List<Any?> {
            i++
            val out = ArrayList<Any?>()
            ws()
            if (i < s.length && s[i] == ']') { i++; return out }
            while (true) {
                ws(); out.add(value()); ws()
                if (i >= s.length) throw JsonError("unterminated array")
                if (s[i] == ',') { i++; ws(); if (i < s.length && s[i] == ']') { i++; return out }; continue }
                if (s[i] == ']') { i++; return out }
                throw JsonError("expected , or ] at $i")
            }
        }
        fun obj(): Map<String, Any?> {
            i++
            val out = LinkedHashMap<String, Any?>()
            ws()
            if (i < s.length && s[i] == '}') { i++; return out }
            while (true) {
                ws()
                if (i >= s.length || s[i] != '"') throw JsonError("expected key at $i")
                val k = str(); ws()
                if (i >= s.length || s[i] != ':') throw JsonError("expected : at $i")
                i++; ws()
                out[k] = value(); ws()
                if (i >= s.length) throw JsonError("unterminated object")
                if (s[i] == ',') { i++; ws(); if (i < s.length && s[i] == '}') { i++; return out }; continue }
                if (s[i] == '}') { i++; return out }
                throw JsonError("expected , or } at $i")
            }
        }
    }

    fun quote(s: String): String {
        val sb = StringBuilder("\"")
        for (c in s) when (c) {
            '"' -> sb.append("\\\""); '\\' -> sb.append("\\\\"); '\n' -> sb.append("\\n")
            '\r' -> sb.append("\\r"); '\t' -> sb.append("\\t")
            else -> if (c < ' ') sb.append(String.format("\\u%04x", c.code)) else sb.append(c)
        }
        return sb.append('"').toString()
    }
}

// ------------------------------------------------------------------ settings

enum class AutosaveMode(val id: String) {
    OFF("off"), AFTER_DELAY("afterDelay"), ON_FOCUS_CHANGE("onFocusChange");
    companion object { fun parse(s: String?) = values().firstOrNull { it.id == s } }
}

data class Settings(
    val fontSize: Float = 14f,
    val tabSize: Int = 4,
    val insertSpaces: Boolean = true,
    val theme: String = "darcula",
    val wordWrap: Boolean = false,
    val autosave: AutosaveMode = AutosaveMode.OFF,
    val linkAccess: String = "terminal",
    val autosaveDelayMs: Int = 1000,
    val showWelcome: Boolean = true,
    // F2 shows the rename plan and waits for a second Enter before writing anything. OFF BY DEFAULT: the flag-off path is the
    // path that exists today, byte for byte, so this cannot change a build that does not ask for it. See lspRename for what
    // the preview shows and what it does not prove. The comma above is load-bearing: showWelcome is the last parameter of
    // this list, so inserting a parameter after it without one is a syntax error, which is how this line was found.
    val renamePreview: Boolean = false,
    // FORMAT ON SAVE: run the file's formatter before the write, for Python. Off by default, and the flag-off path is the
    // path that exists today byte for byte. See MainActivity.formatThenWrite for what happens when the formatter cannot
    // run - the save still happens, and the status line says it was not formatted.
    val formatOnSave: Boolean = false,
    // LINE NUMBERS: on by default, because a code editor without them cannot be read against a stack trace. Off is for
    // prose, where the gutter is a column of numbers the reader never uses and the width is worth more than the numbers.
    val lineNumbers: Boolean = true,
    // LINE SPACING: a multiplier on the font's own line height. 1.0 is the editor's default and the value every existing
    // settings file gets, so nothing changes for a reader who does not ask. On a phone the default is tight enough that a
    // long line of code is hard to track, and the fix is one number rather than a new font.
    val lineSpacing: Float = 1.0f
) {
    companion object {
        const val FONT_MIN = 8f
        const val FONT_MAX = 40f
        const val TAB_MIN = 1
        const val TAB_MAX = 16
        const val DELAY_MIN = 200
        const val DELAY_MAX = 60_000
        const val SPACING_MIN = 0.8f
        const val SPACING_MAX = 2.0f
        val THEMES = listOf("darcula", "ayu-dark", "solarized_dark", "quietlight")
    }

    /** Clamp every value into its legal range. */
    fun sanitized() = copy(
        fontSize = fontSize.coerceIn(FONT_MIN, FONT_MAX).let { if (it.isNaN()) 14f else it },
        tabSize = tabSize.coerceIn(TAB_MIN, TAB_MAX),
        theme = if (theme in THEMES) theme else THEMES[0],
        autosaveDelayMs = autosaveDelayMs.coerceIn(DELAY_MIN, DELAY_MAX),
        lineSpacing = lineSpacing.coerceIn(SPACING_MIN, SPACING_MAX).let { if (it.isNaN()) 1.0f else it },
        linkAccess = if (linkAccess == "full") "full" else "terminal"
    )

    fun toJson(): String = buildString {
        append("{\n")
        append("  \"fontSize\": ").append(if (fontSize % 1f == 0f) fontSize.toInt().toString() else fontSize.toString()).append(",\n")
        append("  \"tabSize\": $tabSize,\n")
        append("  \"insertSpaces\": $insertSpaces,\n")
        append("  \"theme\": ").append(MiniJson.quote(theme)).append(",\n")
        append("  \"wordWrap\": $wordWrap,\n")
        append("  \"autosave\": ").append(MiniJson.quote(autosave.id)).append(",\n")
        append("  \"autosaveDelayMs\": $autosaveDelayMs,\n")
        append("  \"linkAccess\": ").append(MiniJson.quote(linkAccess)).append(",\n")
        // THE COMMA ON showWelcome IS THE SAME TRAP AS THE CONSTRUCTOR'S: it was the last line of this object and carried no
        // comma, so appending a field after it emitted `"showWelcome": true` followed by `"renamePreview": false` with nothing
        // between them - invalid JSON, which SettingsCodec.parse rejects, which the round-trip test then reports as a settings
        // value that did not survive. A field appended to an object has to bring its predecessor's comma with it.
        append("  \"showWelcome\": $showWelcome,\n")
        append("  \"renamePreview\": $renamePreview,\n")
        append("  \"formatOnSave\": $formatOnSave,\n")
        append("  \"lineNumbers\": $lineNumbers,\n")
        append("  \"lineSpacing\": ").append(if (lineSpacing % 1f == 0f) lineSpacing.toInt().toString() else lineSpacing.toString()).append("\n")
        append("}\n")
    }
}

class SettingsParseResult(val settings: Settings, val warnings: List<String>)

object SettingsCodec {
    /** Lenient: bad/unknown fields are skipped with a warning; invalid JSON returns [base] + warning. */
    fun parse(json: String, base: Settings = Settings()): SettingsParseResult {
        val w = ArrayList<String>()
        val root = try { MiniJson.parse(json) } catch (e: MiniJson.JsonError) {
            return SettingsParseResult(base, listOf("invalid JSON: ${e.message}"))
        }
        if (root !is Map<*, *>) return SettingsParseResult(base, listOf("settings root must be an object"))
        var s = base
        for ((k, v) in root) {
            when (k) {
                "fontSize" -> if (v is Number) s = s.copy(fontSize = v.toFloat()) else w.add("fontSize: expected number")
                "tabSize" -> if (v is Number) s = s.copy(tabSize = v.toInt()) else w.add("tabSize: expected number")
                "insertSpaces" -> if (v is Boolean) s = s.copy(insertSpaces = v) else w.add("insertSpaces: expected boolean")
                "theme" -> if (v is String) { if (v in Settings.THEMES) s = s.copy(theme = v) else w.add("theme: unknown '$v', use one of ${Settings.THEMES.joinToString()}") } else w.add("theme: expected string")
                "wordWrap" -> if (v is Boolean) s = s.copy(wordWrap = v) else w.add("wordWrap: expected boolean")
                "autosave" -> {
                    val m = AutosaveMode.parse(v as? String)
                    if (m != null) s = s.copy(autosave = m) else w.add("autosave: expected off|afterDelay|onFocusChange")
                }
                "autosaveDelayMs" -> if (v is Number) s = s.copy(autosaveDelayMs = v.toInt()) else w.add("autosaveDelayMs: expected number")
                "linkAccess" -> if (v is String) s = s.copy(linkAccess = v) else w.add("linkAccess: expected string")
                "showWelcome" -> if (v is Boolean) s = s.copy(showWelcome = v) else w.add("showWelcome: expected boolean")
                "renamePreview" -> if (v is Boolean) s = s.copy(renamePreview = v) else w.add("renamePreview: expected boolean")
                "formatOnSave" -> if (v is Boolean) s = s.copy(formatOnSave = v) else w.add("formatOnSave: expected boolean")
                "lineNumbers" -> if (v is Boolean) s = s.copy(lineNumbers = v) else w.add("lineNumbers: expected boolean")
                "lineSpacing" -> if (v is Number) s = s.copy(lineSpacing = v.toFloat()) else w.add("lineSpacing: expected number")
                else -> w.add("unknown setting '$k'")
            }
        }
        val clean = s.sanitized()
        if (clean != s) w.add("some values were out of range and were clamped")
        return SettingsParseResult(clean, w)
    }
}

/** Observable holder. Persistence is the caller's job: listen and write toJson(). */
class SettingsStore(initial: Settings = Settings()) {
    var current: Settings = initial.sanitized()
        private set
    private val listeners = ArrayList<(Settings, Settings) -> Unit>()

    fun addListener(l: (old: Settings, new: Settings) -> Unit) { listeners.add(l) }
    fun removeListener(l: (Settings, Settings) -> Unit) { listeners.remove(l) }

    fun update(f: (Settings) -> Settings): Settings {
        val old = current
        val new = f(old).sanitized()
        if (new != old) { current = new; listeners.toList().forEach { it(old, new) } }
        return new
    }

    /** Returns warnings. */
    fun loadJson(json: String): List<String> {
        val r = SettingsCodec.parse(json, Settings())
        update { r.settings }
        return r.warnings
    }

    fun zoom(delta: Float) = update { it.copy(fontSize = it.fontSize + delta) }
    fun cycleTheme(): Settings = update {
        val i = Settings.THEMES.indexOf(it.theme)
        it.copy(theme = Settings.THEMES[(i + 1) % Settings.THEMES.size])
    }
    fun toggleWrap() = update { it.copy(wordWrap = !it.wordWrap) }
    fun toJson() = current.toJson()
}

// ------------------------------------------------------------------ keys

/** Physical-ish key event, UI-agnostic. [key] is a normalized name: "a", "1", "enter", "f5", "up"... */
data class KeyInput(
    val key: String,
    val ctrl: Boolean = false,
    val shift: Boolean = false,
    val alt: Boolean = false,
    val meta: Boolean = false
) {
    fun toChord() = KeyChord(KeyChord.normalizeKey(key), ctrl, shift, alt, meta)
}

data class KeyChord(
    val key: String,
    val ctrl: Boolean = false,
    val shift: Boolean = false,
    val alt: Boolean = false,
    val meta: Boolean = false
) {
    companion object {
        private val ALIASES = mapOf(
            "esc" to "escape", "return" to "enter", "del" to "delete", "ins" to "insert",
            "space" to "space", " " to "space", "pgup" to "pageup", "pgdn" to "pagedown",
            "pagedn" to "pagedown", "arrowup" to "up", "arrowdown" to "down", "arrowleft" to "left",
            "arrowright" to "right", "plus" to "+", "minus" to "-", "comma" to ",", "period" to ".",
            "slash" to "/", "backslash" to "\\"
        )
        private val MODS = mapOf(
            "ctrl" to 0, "control" to 0, "shift" to 1, "alt" to 2, "option" to 2,
            "meta" to 3, "cmd" to 3, "win" to 3, "super" to 3
        )
        private val NAMED = setOf("enter", "tab", "escape", "space", "backspace", "delete", "insert", "home", "end",
            "pageup", "pagedown", "up", "down", "left", "right")

        fun normalizeKey(k: String): String {
            val l = if (k.length == 1) k.lowercase() else k.lowercase().trim()
            return ALIASES[l] ?: l
        }

        private fun validKey(k: String) =
            k in NAMED || (k.length == 1 && !k[0].isWhitespace()) || Regex("^f([1-9]|1[0-9]|2[0-4])$").matches(k)

        /** "ctrl+shift+p" -> chord, or null if malformed. A lone "+" key is written "ctrl+plus". */
        fun parse(s: String): KeyChord? {
            val parts = s.trim().split('+').map { it.trim() }
            if (parts.any { it.isEmpty() }) return null
            val flags = BooleanArray(4)
            for (m in parts.dropLast(1)) {
                val i = MODS[m.lowercase()] ?: return null
                if (flags[i]) return null
                flags[i] = true
            }
            val key = normalizeKey(parts.last())
            if (MODS.containsKey(key) || !validKey(key)) return null
            return KeyChord(key, flags[0], flags[1], flags[2], flags[3])
        }
    }

    override fun toString(): String = buildList {
        if (ctrl) add("ctrl"); if (shift) add("shift"); if (alt) add("alt"); if (meta) add("meta"); add(key)
    }.joinToString("+")
}

/** One or more chords: "ctrl+k ctrl+s". */
data class KeySeq(val chords: List<KeyChord>) {
    companion object {
        fun parse(s: String): KeySeq? {
            val parts = s.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
            if (parts.isEmpty() || parts.size > 3) return null
            val cs = parts.map { KeyChord.parse(it) ?: return null }
            return KeySeq(cs)
        }
    }
    override fun toString() = chords.joinToString(" ")
}

// ------------------------------------------------------------------ keymap

// surface: this chord is answered by the app even while a text surface - the terminal - has the focus. It is a
// SECOND AXIS, not a third value of whenCtx: F9 needs a caret (editor-scope) AND has to reach the debugger from
// the terminal, so one field cannot say both.
data class Binding(val seq: KeySeq, val command: String, val whenCtx: String? = null, val user: Boolean = false,
                   val surface: Boolean = false)

data class Conflict(val a: Binding, val b: Binding, val kind: Kind) {
    /**
     * SAME = one chord that two commands both claim, where at least one of them applies in the other's context.
     * PREFIX = one sequence is a strict prefix of the other, which is the same collision one keystroke later.
     */
    enum class Kind { SAME, PREFIX }
}

class KeymapIssue(val index: Int, val message: String)

class Keymap(val bindings: List<Binding>, val issues: List<KeymapIssue> = emptyList()) {

    /** Chords two commands both claim, and prefix clashes between bindings with different commands. */
    val conflicts: List<Conflict> by lazy { findConflicts(bindings) }

    fun forCommand(cmd: String) = bindings.filter { it.command == cmd }

    companion object {
        /**
         * THE COMMAND A CHORD RUNS WHEN THE FOCUS IS A PANE WITH NO CARET - the panel or the tree - or null when the
         * chord is editor-scoped (the pane keeps it, because the command would have nothing to act on) or unbound.
         *
         * These live on the companion, not on an instance, because both callers hold only the chord and a binding list:
         * ChordScope.route and the panel/tree route in dispatchKeyEvent. An instance method here would have read as
         * `Keymap.globalCommand(...)` at every call site and been unresolved, which is exactly what the first cut of
         * this did.
         */
        fun globalCommand(chord: String, bindings: List<Binding> = DEFAULTS): String? =
            bindings.firstOrNull { it.whenCtx == null && !it.command.startsWith("-") && chordIs(it, chord) }?.command

        /**
         * THE COMMAND A CHORD RUNS FROM A TEXT SURFACE, or null when the surface keeps the chord. This is the table the
         * terminal route reads, and it is the same one the palette and the panel read: a chord's membership is written
         * once, in SURFACE_SCOPED.
         */
        fun surfaceCommand(chord: String, bindings: List<Binding> = DEFAULTS): String? =
            bindings.firstOrNull { it.surface && !it.command.startsWith("-") && chordIs(it, chord) }?.command

        /** The command a single-chord [chord] is bound to, whatever its scope, or null when nothing binds it. */
        fun boundCommand(chord: String, bindings: List<Binding> = DEFAULTS): String? =
            bindings.firstOrNull { !it.command.startsWith("-") && chordIs(it, chord) }?.command

        /**
         * A BINDING IS ONE CHORD AND THAT CHORD IS THIS ONE. "+" and "=" are one key: the table writes Ctrl+plus, and
         * the device reports the physical key as KEYCODE_EQUALS, so a lookup that compared only the rendered text would
         * say Ctrl+= is unbound and leave a global chord to the pane. (The hand branches treat the two as one key.)
         */
        private fun chordIs(b: Binding, chord: String): Boolean {
            if (b.seq.chords.size != 1) return false
            val c = b.seq.chords[0]
            return c.toString() == chord || (c.key == "+" && c.copy(key = "=").toString() == chord)
        }

        /**
         * THE COMMANDS THAT NEED A CARET OR A BUFFER. Everything else is global: it acts on the app, the session or the
         * workspace and is answered wherever the focus is. This set is the only place the split is written down; the
         * generated table (tools/qa/keymap_defaults.txt, fourth column) and ChordScope both derive from it, and
         * gen_keymap_defaults.py parses it out of this file so there is no second copy to drift.
         */
        /**
         * THE CHORDS THE APP ANSWERS EVEN WHILE A TEXT SURFACE HAS THE FOCUS.
         *
         * A terminal is a text surface first, so it keeps what a shell reads: Ctrl+C is SIGINT, Ctrl+P is history-previous,
         * Ctrl+W kills a word. But an app chord that a shell only happens to share a key with must still reach the app, or
         * the palette dies the moment the terminal has the focus - which is exactly what happened: Ctrl+P and Ctrl+Shift+P
         * did nothing in the terminal, and the same class of silence was measured for Ctrl+F5 and Ctrl+Shift+P from the Git
         * palette. The terminal route reads THIS set instead of a hand-written list of keycodes.
         *
         * THE RULE FOR MEMBERSHIP, because the next person will otherwise add by symmetry: a chord belongs here when a shell
         * or an editor has a meaning for it that the user would miss more than the app command. Ctrl+P is the example -
         * VS Code's own shell-skip list names it for exactly this reason - and Ctrl+C is the counter-example: it stays with
         * the shell. F5, F9 and F11 are here because no shell reads them.
         */
        val SURFACE_SCOPED: Set<String> = setOf(
            "palette.files", "palette.commands", "git.status", "view.explorerTree", "settings.open",
            "run.start", "debug.start", "debug.toggleBreakpoint", "debug.step", "debug.return",
            // THE SEVENTEEN CHORDS THE SHELL WAS SWALLOWING. Measured on this tree: of the 69 single-chord defaults,
            // 42 never reached the app while the terminal had the focus - 19 of them need a caret and belong on that
            // side of the line, and 23 need none. Six of the 23 are keys a shell reads, and they stay with the shell:
            // Ctrl+S is XOFF, which freezes terminal output - a user pressing it wants to save, not to freeze, but a
            // shell that never sees it cannot be stopped from a chord either, and the honest thing is to leave the key
            // where the shell put it rather than to make Ctrl+S mean two things depending on the pane; Ctrl+O is
            // operate-and-get-next, Ctrl+N next-history, Ctrl+W kill-word, Ctrl+G abort and Ctrl+B backward-char.
            // The other seventeen have no meaning to a shell and every one of them was a dead key in the terminal:
            // their branches exist (each names the command's own action) and sit after the terminal takes the key, so
            // until this set named them the chord was consumed by the PTY and the command never ran.
            "file.saveAs", "tab.next", "tab.prev", "view.toggleWrap", "view.zoomIn", "view.zoomOut",
            "lsp.typeDefinition", "lsp.quickfix", "file.openFolder", "palette.recent", "search.replaceInFiles",
            "file.closeOthers", "file.saveAll", "lsp.hover", "go.outline", "remote.tree", "remote.browse",
        )

        val EDITOR_SCOPED: Set<String> = setOf(
            "edit.selectNext", "edit.selectLine", "edit.selectWholeLines", "edit.toggleComment", "edit.toggleBlockComment", "edit.deleteLine", "edit.duplicateLine",
            "edit.duplicateSelection",
            "edit.moveLineUp", "edit.moveLineDown", "edit.redo", "edit.indent", "edit.outdent", "find.replace",
            // THE FIVE EDITS AND THE BRACKET JUMP NEED A CARET, so a pane without one keeps their chords instead of
            // running them against a document nobody is looking at - the same rule the buffer commands below follow.
            "edit.insertLineBelow", "edit.insertLineAbove", "edit.joinLines", "edit.duplicateSelection",
            "edit.trimTrailing", "go.bracket",
            // COPY LINE UP AND SELECT-ENCLOSING-BRACKETS both act on the caret, and their branches already require the
            // editor's focus: a pane has no caret to copy a line from or a block to select, so it keeps the chord.
            "edit.duplicateUp", "go.encloseBrackets",
            // UNDO, CUT, COPY, PASTE AND SELECT-ALL ARE BUFFER COMMANDS. They act on a caret and a selection, and a pane
            // has neither, so running them from the panel or the tree would silently edit or overwrite a document the
            // user is not looking at. The pane keeps the chord; nothing happens, which is the honest outcome.
            "edit.undo", "edit.cut", "edit.copy", "edit.paste", "edit.selectAll",
            // THE LANGUAGE COMMANDS ARE NOT BUFFER COMMANDS, and they were in this set by symmetry with the edit.* rows
            // above. They do not act on the focused surface: they act on the ACTIVE DOCUMENT AND THE CARET THE EDITOR
            // KEEPS, which exist whether the focus is the editor, the tree or the panel. Listing them here meant the
            // chord was handed to a pane that has no language command to run, so Find References issued from the tree
            // did nothing at all - one `keymap pane-keeps why=editor-scope` line in the log and no request, which read
            // from the outside like a session that had stopped answering. They are global: the tree and the panel
            // answer them, and lspPython already says result=nodoc when there is no document to act on.
            "debug.toggleBreakpoint", "debug.step", "debug.return", "git.diff",
        )

        /** Command ids use "area.action". UI owner maps them to real actions. */
        val DEFAULTS: List<Binding> = listOf(
            "ctrl+s" to "file.save",  "ctrl+shift+s" to "file.saveAs", "ctrl+n" to "file.new",
            "ctrl+o" to "file.open", "ctrl+w" to "tab.close", "ctrl+tab" to "tab.next",
            "ctrl+shift+tab" to "tab.prev", "ctrl+p" to "palette.files",
            "ctrl+shift+p" to "palette.commands", "ctrl+f" to "find.open", "ctrl+h" to "find.replace",
            // advertised in the palette as Markdown: Preview and answered in dispatchKeyEvent and in the InputConnection:
            // without this row the binding table and showKeyList disagreed about a chord the app implements
            "ctrl+shift+v" to "markdown.preview",
            "ctrl+shift+f" to "search.project", "ctrl+g" to "goto.line", "ctrl+z" to "edit.undo", "ctrl+shift+z" to "edit.redo",
            "ctrl+y" to "edit.redo", "ctrl+x" to "edit.cut", "ctrl+c" to "edit.copy", "ctrl+v" to "edit.paste",
            "ctrl+a" to "edit.selectAll", "ctrl+d" to "edit.selectNext", "ctrl+l" to "edit.selectWholeLines",
            // CTRL+L IS SELECT WHOLE LINES, BY MAIN'S DECISION (QA via main, 2026-12-28). It used to run edit.selectLine,
            // which is why this lane first gave the whole-lines command Alt+L and said so; main asked for Ctrl+L
            // explicitly and described the whole-lines BEHAVIOUR (an existing selection extends rather than being
            // replaced), so the two commands SWAP: Ctrl+L grows a selection to whole lines, Alt+L keeps Select Line
            // reachable. Neither command loses its route.
            "alt+l" to "edit.selectLine",
            "ctrl+/" to "edit.toggleComment", "shift+alt+a" to "edit.toggleBlockComment", "ctrl+shift+k" to "edit.deleteLine",
            "ctrl+shift+d" to "edit.duplicateLine", "shift+alt+d" to "edit.duplicateSelection", "alt+up" to "edit.moveLineUp",
            "alt+down" to "edit.moveLineDown", "tab" to "edit.indent", "shift+tab" to "edit.outdent",
            "ctrl+b" to "view.toggleSidebar", "ctrl+`" to "view.toggleTerminal",
            "alt+z" to "view.toggleWrap", "ctrl+plus" to "view.zoomIn",
            "ctrl+-" to "view.zoomOut", "ctrl+k ctrl+t" to "view.cycleTheme",
            "ctrl+k ctrl+s" to "settings.keybindings", "ctrl+," to "settings.open",
            "f12" to "lsp.gotoDefinition", "shift+f12" to "lsp.references", "f2" to "lsp.rename",
            "f5" to "run.start", "f9" to "debug.toggleBreakpoint", "ctrl+f5" to "debug.start",
            "f11" to "debug.step", "shift+f11" to "debug.return",
            // F10, F6 AND SHIFT+F6 ARE NOT DEBUG CHORDS OUTSIDE A PDB SESSION, and the table used to say they were: F10
            // opens the menu bar (MainActivity.kt:2466, unless pdb is at its prompt), F6 and Shift+F6 cycle the focus
            // between parts. The palette shows a command's keys from its own Cmd, so this table was the last place still
            // advertising debug.next / debug.continue / debug.quit for keys that do something else.
            "f10" to "view.menuBar", "f6" to "view.nextPart", "shift+f6" to "view.prevPart",
            "ctrl+shift+g" to "git.status", "ctrl+shift+e" to "view.explorerTree", "alt+d" to "git.diff",
            "ctrl+shift+y" to "lsp.typeDefinition", "ctrl+." to "lsp.quickfix",
            // The problems step. A single-chord default is documented here and handled in the editor's own key
            // block, the way F2 and F12 are: the keymap layer dispatches user bindings and multi-chord sequences.
            "alt+f8" to "problems.next", "alt+shift+f8" to "problems.prev", "ctrl+t" to "symbols.project",
            // THE TWENTY CHORDS A KEYBOARD-FIRST USER REACHES FOR, WHICH THIS TABLE DID NOT CARRY.
            //
            // Every one of them was already reachable twice over - a hand branch in dispatchKeyEvent answers the key and
            // a palette entry advertises the chord - and neither the table nor a keyRan() literal said so. The table is
            // the population the device row presses and the thing keybindings.json is layered over, so a chord missing
            // here is a chord a user cannot discover, cannot override and cannot see removed: a shortcut only the branch
            // knew about. Eleven of the twenty take VS Code's own chord for the same command, so a VS Code user's hands
            // already know them. Eight are the ones where VS Code's chord was taken or never existed - Ctrl+J is the
            // panel toggle here, so join-lines moves to Ctrl+Shift+J; Ctrl+Shift+E focuses the tree, F and G open the
            // search and git palettes and D duplicates the line, so the five panels take Ctrl+Shift+1..5, the order the
            // sidebar lists them in; duplicate-selection and trim-trailing-whitespace have no VS Code default at all.
            // The twentieth, terminal.close on Ctrl+Shift+W, is VS Code's close-WINDOW chord: it keeps the key the
            // palette has advertised for closing the terminal since that branch was written, because moving a chord
            // users have been told about is a worse change than borrowing one for a command this app does not have.
            //
            // THE PHONE CONSTRAINT, because this is a phone-first editor. Each chord is a modifier plus one ordinary
            // key: none needs a key a phone keyboard does not have, none needs three modifiers, and none is a two-stroke
            // sequence, because a soft keyboard produces a modifier and a letter rather than a prefix mode. Shift+Alt and
            // Ctrl+Shift are already this table's shapes (block comment, format, delete line), and the panel digits sit on
            // the same row as the Ctrl+1/Ctrl+2 focus chords they sit beside.
            //
            // THE BACKSLASH IS SPELLED "backslash" AND NOT A LITERAL. KeyChord.parse resolves the alias, while the
            // generator reads this file as text: a Kotlin "ctrl+\\" would reach tools/qa/keymap_defaults.txt with two
            // backslashes in it and the device row would refuse a chord it cannot send.
            "ctrl+enter" to "edit.insertLineBelow", "ctrl+shift+enter" to "edit.insertLineAbove",
            "ctrl+shift+j" to "edit.joinLines", "shift+alt+d" to "edit.duplicateSelection",
            "shift+alt+t" to "edit.trimTrailing",
            "ctrl+shift+t" to "file.reopenClosed", "ctrl+shift+m" to "palette.problems",
            "ctrl+j" to "view.togglePanel", "ctrl+backslash" to "view.split",
            "ctrl+1" to "view.focusLeft", "ctrl+2" to "view.focusRight",
            "ctrl+shift+1" to "view.explorerPanel", "ctrl+shift+2" to "view.searchPanel",
            "ctrl+shift+3" to "view.gitPanel", "ctrl+shift+4" to "view.runPanel",
            "ctrl+shift+5" to "view.devicesPanel",
            "ctrl+shift+`" to "terminal.new", "ctrl+shift+w" to "terminal.close",
            "shift+alt+f" to "lsp.format", "ctrl+shift+backslash" to "go.bracket",
            // THIRTEEN CHORDS THE PALETTE ALREADY ADVERTISED AND THIS TABLE DID NOT CARRY.
            //
            // Every one of them is printed beside its command in the palette, so a user has been told to press it; the
            // table is what keybindings.json is layered over and what the device row presses, so a chord missing here
            // is a chord that cannot be discovered from the keymap, cannot be removed and cannot be overridden. Five of
            // the thirteen (Shift+Alt+Up, Ctrl+Shift+O, Ctrl+E, Shift+F5, Ctrl+Shift+H) already log which command they
            // ran, so for them this table row is the whole fix; the other eight (Ctrl+Alt+W, Ctrl+Alt+S, F8, Alt+H,
            // Alt+O, Ctrl+Alt+], Alt+E, Ctrl+Shift+R) run the right command in silence, and their branches now say so.
            //
            // NOT ONE OF THEM IS A NEW KEY. That is the point of the group: binding a second chord to a command that
            // already answers one would have been the mistake this list exists to avoid.
            "shift+alt+up" to "edit.duplicateUp", "ctrl+shift+o" to "file.openFolder",
            "ctrl+e" to "palette.recent", "shift+f5" to "run.rerun",
            "ctrl+shift+h" to "search.replaceInFiles",
            "ctrl+alt+w" to "file.closeOthers", "ctrl+alt+s" to "file.saveAll",
            "f8" to "terminal.errors", "alt+h" to "lsp.hover", "alt+o" to "go.outline",
            "ctrl+alt+]" to "go.encloseBrackets", "alt+e" to "remote.tree", "ctrl+shift+r" to "remote.browse"
        ).map { (k, c) -> Binding(KeySeq.parse(k)!!, c) }
            // Alt+D is the diff view only where the editor has focus: in the terminal Alt+D is readline kill-word,
            // and it has to reach the shell instead of opening a pane over it.
            .map { if (it.command == "git.diff") it.copy(whenCtx = "editorFocus") else it }
            // THE SCOPE OF EACH CHORD, WRITTEN ONCE. `editorFocus` means the chord needs a caret or a buffer and must not
            // be answered from a pane that has neither; a null context is global and is answered wherever the focus is.
            // The panel and tree routes read this same list through ChordScope (see dispatchKeyEvent), and
            // tools/qa/keymap_defaults.txt carries it as a generated fourth column - so the route and the row read one
            // table instead of two descriptions of one thing.
            .map { if (it.command in EDITOR_SCOPED) it.copy(whenCtx = "editorFocus") else it }
            // THE SECOND AXIS, MARKED ON THE BINDING. A command in SURFACE_SCOPED is answered from the terminal too; see
            // the set for the membership rule and for why this is not a value of whenCtx.
            .map { if (it.command in SURFACE_SCOPED) it.copy(surface = true) else it }

        /**
         * User file: JSON array of {"key": "ctrl+k ctrl+x", "command": "foo.bar", "when": "editorFocus"}.
         * A command starting with "-" removes that command's matching default (VS Code style).
         * User bindings come after defaults and win on the same key+context. Bad entries are reported
         * in [Keymap.issues] and skipped.
         */
        fun load(userJson: String?, defaults: List<Binding> = DEFAULTS): Keymap {
            if (userJson.isNullOrBlank()) return Keymap(defaults)
            val issues = ArrayList<KeymapIssue>()
            val root = try { MiniJson.parse(userJson) } catch (e: MiniJson.JsonError) {
                return Keymap(defaults, listOf(KeymapIssue(-1, "invalid JSON: ${e.message}")))
            }
            if (root !is List<*>) return Keymap(defaults, listOf(KeymapIssue(-1, "keybindings root must be an array")))
            var list = defaults.toMutableList()
            root.forEachIndexed { i, e ->
                val m = e as? Map<*, *>
                val key = m?.get("key") as? String
                val cmd = m?.get("command") as? String
                if (key == null || cmd == null || cmd.isBlank()) { issues.add(KeymapIssue(i, "needs string 'key' and 'command'")); return@forEachIndexed }
                val seq = KeySeq.parse(key)
                if (seq == null) { issues.add(KeymapIssue(i, "bad key '$key'")); return@forEachIndexed }
                val wh = (m["when"] as? String)?.trim()?.ifEmpty { null }
                if (cmd.startsWith("-")) {
                    val target = cmd.substring(1)
                    val before = list.size
                    list = list.filterNot { it.seq == seq && it.command == target && it.whenCtx == wh }.toMutableList()
                    if (list.size == before) issues.add(KeymapIssue(i, "nothing to remove for '$key' -> $target"))
                } else {
                    // user binding replaces any earlier binding on same seq+context
                    list.removeAll { it.seq == seq && it.whenCtx == wh }
                    list.add(Binding(seq, cmd, wh, user = true))
                }
            }
            return Keymap(list, issues)
        }

        /**
         * THE ONE CONFLICT THE APPLIED TOAST NAMES, out of whatever findConflicts found.
         *
         * This used to be `firstOrNull { it.a.user || it.b.user }` at the call site, which asked for a user binding on
         * one side before saying anything. That filter hid exactly the collision findConflicts was fixed to report:
         * two shipped defaults on one chord, neither of them the user's, one of them dead. A user who never opened
         * keybindings.json would apply their file, read "Keybindings applied", and never hear that a key they press
         * does nothing. Fixing the function and leaving the filter is fixing a function and not its caller, so the
         * toast now says whatever the table found.
         */
        fun firstConflictMessage(conflicts: List<Conflict>): String? =
            conflicts.firstOrNull()?.let { "conflict: ${it.a.seq} and ${it.b.seq}" }

        fun findConflicts(bs: List<Binding>): List<Conflict> {
            val out = ArrayList<Conflict>()
            for (i in bs.indices) for (j in i + 1 until bs.size) {
                val a = bs[i]; val b = bs[j]
                if (a.command == b.command) continue
                val ctxClash = a.whenCtx == b.whenCtx || a.whenCtx == null || b.whenCtx == null
                if (!ctxClash) continue
                // ONE CHORD, TWO COMMANDS, IS A CONFLICT WHATEVER THE CONTEXTS - and this line used to ask for equal
                // contexts as well, which made the worst pair invisible: a global binding and a scoped one on the same
                // chord are both live in the scoped one's context, the global one is what every route finds first, and
                // so the scoped command is dead everywhere while the table reads as if both work. That pair is
                // ctxClash by the line above and was reported by neither branch below - not SAME (the contexts
                // differ) and not PREFIX (the sequences are equal) - so nothing in the app ever said it. A scoped
                // binding against a scoped binding in a DIFFERENT context is not a conflict: editorFocus and
                // terminalFocus never hold at once, and ctxClash has already excluded it.
                if (a.seq == b.seq) out.add(Conflict(a, b, Conflict.Kind.SAME))
                else {
                    val x = a.seq.chords; val y = b.seq.chords
                    val (s, l) = if (x.size <= y.size) x to y else y to x
                    if (s.size < l.size && l.subList(0, s.size) == s) out.add(Conflict(a, b, Conflict.Kind.PREFIX))
                }
            }
            return out
        }
    }
}

/**
 * WHAT A PANE WITH NO CARET SHOULD DO WITH A CHORD.
 *
 * The panel and the tree used to be a wall: any key that no earlier branch claimed was consumed by panelKey/treeKey and
 * nothing said why, so Ctrl+Shift+Y in the Git panel ran nothing and logged only `result=none` - the chord died because
 * no decision had been made about it, which is worse than a decision that says no. This is that decision, in one place
 * and pure, so a JVM test can hold it: a global chord is run through the command table wherever the focus is, and an
 * editor chord is left to the pane.
 */
object ChordScope {
    enum class Route { RUN_GLOBAL, PANE_HANDLES }

    fun route(focusIsPane: Boolean, chord: String, bindings: List<Binding> = Keymap.DEFAULTS): Route =
        if (focusIsPane && Keymap.globalCommand(chord, bindings) != null) Route.RUN_GLOBAL else Route.PANE_HANDLES

    /**
     * THE THIRD STATE: the command a chord runs when the focus is a TEXT SURFACE, or null when the surface keeps it.
     *
     * A pane with no caret and a text surface are different questions. The panel and the tree have nothing to type into, so
     * a global chord is simply answered; the terminal types, so it keeps every chord a shell reads and gives back only the
     * ones the app has reserved (Keymap.SURFACE_SCOPED). Ctrl+C therefore reaches the shell and Ctrl+P opens the palette,
     * from the same table, with no list of keycodes in the route.
     */
    fun surface(focusIsSurface: Boolean, chord: String, bindings: List<Binding> = Keymap.DEFAULTS): String? =
        if (focusIsSurface) Keymap.surfaceCommand(chord, bindings) else null
}

// ------------------------------------------------------------------ dispatcher

sealed class DispatchResult {
    /** Run this command; the key was consumed. */
    data class Command(val id: String) : DispatchResult()
    /** First chord(s) of a multi-chord binding matched; key consumed, waiting for more. */
    data class Pending(val chords: List<KeyChord>) : DispatchResult()
    /** Nothing bound: let the editor insert the character / handle normally. */
    object None : DispatchResult() { override fun toString() = "None" }
    /** A pending sequence was broken by this key; it is consumed (like VS Code) and the state reset. */
    data class Cancelled(val chords: List<KeyChord>) : DispatchResult()
}

/**
 * Turns [KeyInput]s into command ids. [contexts] is queried per dispatch for active `when` names
 * (e.g. "editorFocus"); a binding with whenCtx == null always applies, and context-specific bindings
 * win over global ones. Pure modifier presses should not be passed in.
 */
class KeymapDispatcher(
    keymap: Keymap,
    private val contexts: () -> Set<String> = { emptySet() }
) {
    var keymap: Keymap = keymap
        set(v) { field = v; reset() }
    private var pending = ArrayList<KeyChord>()

    val isPending get() = pending.isNotEmpty()
    fun reset() = pending.clear()

    fun dispatch(input: KeyInput): DispatchResult {
        val chord = input.toChord()
        if (chord.key in setOf("ctrl", "shift", "alt", "meta", "control")) return DispatchResult.None
        val ctx = contexts()
        val active = keymap.bindings.filter { it.whenCtx == null || it.whenCtx in ctx }
        val wasPending = pending.isNotEmpty()
        val seq = pending + chord
        // later bindings win: a user binding beats any default, context-specific or not; between defaults the
        // context-specific one beats the global one
        val rank = compareBy<Binding>({ if (it.user) 1 else 0 }, { if (it.whenCtx != null) 1 else 0 })
        val exact = active.filter { it.seq.chords == seq }.maxWithOrNull(rank)
        val longer = active.any { it.seq.chords.size > seq.size && it.seq.chords.subList(0, seq.size) == seq }
        return when {
            exact != null && !(longer && false) -> { pending.clear(); DispatchResult.Command(exact.command) }
            longer -> { pending = ArrayList(seq); DispatchResult.Pending(seq) }
            wasPending -> { val c = seq; pending.clear(); DispatchResult.Cancelled(c) }
            else -> DispatchResult.None
        }
    }
}
