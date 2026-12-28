package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File

/**
 * EVERY DEFAULT CHORD MUST REACH ITS OWN COMMAND.
 *
 * Seven of the default bindings did not do what the table said, and nothing noticed for weeks: four were dead
 * (Ctrl+Shift+Y, F9, F11, Shift+F11) and three ran a different command (Ctrl+F5 ran the file instead of starting pdb,
 * Ctrl+Shift+D selected the next match instead of duplicating the line, Ctrl+Shift+Z undid instead of redoing). The
 * cause is structural: `reloadKeymap` hands the keymap dispatcher only user bindings and multi-chord sequences, so
 * every default single-chord binding is implemented by hand in `dispatchKeyEvent`. The table is documentation and the
 * handlers are the implementation, and nothing compared them.
 *
 * This compares them. It reads the population from `tools/qa/keymap_defaults.txt` - written by
 * `tools/qa/gen_keymap_defaults.py`, which is the only parser of Keymap.DEFAULTS, and read by the device row too - so
 * there is one parser and two consumers rather than a second list that rots the same way the router did.
 *
 * WHAT IT CATCHES. A default with no branch at all, and a branch whose action is not the one its command id runs. The
 * second half is the important one: a check for absence alone passed on the day the three mis-routed chords were live.
 *
 * WHAT IT CANNOT CATCH, said plainly. It matches the *action name*, not its arguments: two chords can share a call and
 * differ in parameters (`openPalette(FILES)` against `openPalette(COMMANDS)`), and a parameter swap would pass here.
 * The device row that presses every chord is the witness for that half.
 */
class KeymapDispatchTest {
    private val repo = File("..")
    private val table = File(repo, "tools/qa/keymap_defaults.txt")
    private val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
    private val sora = File(repo, "sora-editor/src/main/java/io/github/rosemoe/sora/widget/EditorKeyEventHandler.java").readText()

    /**
     * THE DISAGREEMENTS THAT ARE DECISIONS RATHER THAN DEFECTS, each with the reason it is one. The test asserts they
     * are still disagreements, so an entry cannot sit here after the code or the table is fixed: whoever fixes one is
     * told to remove its line.
     */
    private val known: Map<String, String> = emptyMap()

    private fun rows(): List<List<String>> =
        table.readLines().filter { it.isNotBlank() && !it.startsWith("#") }.map { it.split("\t") }

    private fun keycodes(key: String): List<String> = when (key) {
        "+" -> listOf("KEYCODE_PLUS", "KEYCODE_EQUALS", "KEYCODE_NUMPAD_ADD")
        "-" -> listOf("KEYCODE_MINUS", "KEYCODE_NUMPAD_SUBTRACT")
        "," -> listOf("KEYCODE_COMMA")
        "." -> listOf("KEYCODE_PERIOD")
        "/" -> listOf("KEYCODE_SLASH")
        "`" -> listOf("KEYCODE_GRAVE")
        "\\" -> listOf("KEYCODE_BACKSLASH")
        // THE BRACKETS, because a chord can end in one: ctrl+alt+] is the select-enclosing-brackets chord, and this map
        // had no entry for it, so the row read "no keycode known for ']'" and redded a binding that works.
        "[" -> listOf("KEYCODE_LEFT_BRACKET")
        "]" -> listOf("KEYCODE_RIGHT_BRACKET")
        "tab" -> listOf("KEYCODE_TAB")
        "up" -> listOf("KEYCODE_DPAD_UP")
        "down" -> listOf("KEYCODE_DPAD_DOWN")
        "left" -> listOf("KEYCODE_DPAD_LEFT")
        "right" -> listOf("KEYCODE_DPAD_RIGHT")
        "escape" -> listOf("KEYCODE_ESCAPE")
        "enter" -> listOf("KEYCODE_ENTER")
        "space" -> listOf("KEYCODE_SPACE")
        "backspace" -> listOf("KEYCODE_DEL")
        "delete" -> listOf("KEYCODE_FORWARD_DEL")
        "insert" -> listOf("KEYCODE_INSERT")
        "home" -> listOf("KEYCODE_MOVE_HOME")
        "end" -> listOf("KEYCODE_MOVE_END")
        "pageup" -> listOf("KEYCODE_PAGE_UP")
        "pagedown" -> listOf("KEYCODE_PAGE_DOWN")
        else -> if (key.matches(Regex("f\\d+"))) listOf("KEYCODE_" + key.uppercase())
        else if (key.length == 1 && key[0].isLetterOrDigit()) listOf("KEYCODE_" + key.uppercase())
        else emptyList()
    }

    /** The chord's own key: everything after the last modifier, and "ctrl++" ends in "+". */
    private fun keyOf(chord: String): String =
        if (chord.endsWith("++")) "+" else chord.substringAfterLast('+')

    /**
     * The action a command id runs, taken from the one place the app maps ids to lambdas. The first call in that
     * lambda's text is the action: `"edit.duplicateLine" to { editOp { EditOps.duplicate(it) } }` gives `editOp`, and
     * the router's branch for Ctrl+Shift+D carries the same text.
     */
    /** The text of a command id's own lambda, brace-matched, or null when the id is not in the map at all. */
    private fun lambdaOf(cmd: String): String? {
        val at = src.indexOf("\"$cmd\" to {")
        if (at < 0) return null
        val open = src.indexOf('{', at)
        if (open < 0) return null
        var depth = 0
        var i = open
        while (i < src.length) {
            when (src[i]) {
                '{' -> depth++
                '}' -> { depth--; if (depth == 0) return src.substring(open + 1, i) }
            }
            i++
        }
        return null
    }

    /** The first call in the id's lambda, or null when the lambda is assignments only (`goto.line` is). */
    private fun actionOf(cmd: String): String? {
        val body = lambdaOf(cmd) ?: return null
        return Regex("([A-Za-z_][A-Za-z0-9_]*)\\s*\\(").find(body)?.groupValues?.get(1)
    }

    /**
     * The lines of `dispatchKeyEvent` that could answer a chord: a line naming the keycode, joined with the four that
     * follow it, because a branch may wrap. A neighbouring branch inside that window is a possible false pass, which is
     * the price of not writing a Kotlin parser here; the device row is the other witness.
     */
    /**
     * The lines of the BRANCH that owns a keycode, not a fixed window after the line that names it.
     *
     * THIS READ FIVE LINES AND THE FIX IT WAS MEASURING MOVED THE CALL OUT OF SIGHT. The branch for
     * Ctrl+backtick explains itself in five comment lines between its guard and its call, so the call sat seven
     * lines past a five-line window and this test rejected the very branch the fix had repaired. A window counted
     * in lines is the same defect as a check that cannot fail, one level down: it reads the shape of the text rather
     * than the thing the text does. So the window is the branch's own brace-delimited block now - and when the branch
     * is a single line, that line.
     */
    private fun routerWindows(code: String): List<String> {
        val lines = src.lines()
        val out = ArrayList<String>()
        for ((i, l) in lines.withIndex()) {
            if (!Regex("\\b$code\\b").containsMatchIn(l)) continue
            out.add(blockOwning(lines, i))
        }
        return out
    }

    /** The line at [i] and, when it opens a block, every line through the one that closes it. */
    private fun blockOwning(lines: List<String>, i: Int): String {
        val first = lines[i]
        val out = ArrayList<String>()
        out.add(first)
        var depth = first.count { it == '{' } - first.count { it == '}' }
        if (depth <= 0) {
            // THE KEYCODE CAN BE ONE LINE OF A GUARD THAT OPENS ITS BLOCK FURTHER DOWN. The F10 menu-bar guard is
            // four lines of condition before its brace, so a reader that stopped at the first line would report the
            // branch as absent - a false red, which is the failure a widened window buys if it is widened carelessly.
            // So the scan runs to the brace that opens the statement, then to the one that closes it.
            val indent = first.takeWhile { it == ' ' }.length
            var j = i + 1
            while (j < lines.size && j <= i + 40) {
                val l = lines[j]
                out.add(l)
                depth += l.count { it == '{' } - l.count { it == '}' }
                if (depth > 0) {
                    j++
                    while (j < lines.size && depth > 0) {
                        out.add(lines[j])
                        depth += lines[j].count { it == '{' } - lines[j].count { it == '}' }
                        j++
                    }
                    break
                }
                val blank = l.isBlank()
                val shallower = l.takeWhile { it == ' ' }.length <= indent
                val continues = l.trimEnd().endsWith("||") || l.trimEnd().endsWith("&&") || l.trimEnd().endsWith("(")
                if (!blank && shallower && !continues) break
                j++
            }
        } else {
            var j = i + 1
            while (j < lines.size && depth > 0) {
                out.add(lines[j])
                depth += lines[j].count { it == '{' } - lines[j].count { it == '}' }
                j++
            }
        }
        return out.joinToString("\n")
    }

    /** Null when the chord is fine, otherwise the reason it is not. */
    private fun problem(chord: String, cmd: String, where: String): String? {
        val codes = keycodes(keyOf(chord))
        if (codes.isEmpty()) return "no keycode known for '${keyOf(chord)}'"
        if (where == "editor") {
            val handled = codes.any { Regex("\\b$it\\b").containsMatchIn(sora) }
            return if (handled) null else "marked editor but the base editor has no case for $codes"
        }
        if (lambdaOf(cmd) == null) return "command id '$cmd' is not in cmdIds, so nothing can dispatch it"
        val windows = codes.flatMap { routerWindows(it) }
        if (windows.isEmpty()) return "no router branch names ${codes.first()}"
        // A lambda that is assignments only (goto.line sets a field and a focus) has no action name to look for, so
        // only the branch's presence is asserted for it. Everything else must name its own action.
        val action = actionOf(cmd) ?: return null
        // THE WITNESS LINE NAMES THE COMMAND, SO IT CANNOT BE THE PROOF THAT THE COMMAND RAN. `keyRan("view.toggleTerminal")`
        // contains the action name this compares against, so a branch that logged the chord and then did nothing
        // satisfied the check: a scratch copy with the call deleted and the witness kept passed before this line
        // existed. The witness strings come out of the window first, and what is left has to name the action.
        val cleaned = windows.map { Regex("keyRan\\(\"[^\"]*\"\\)").replace(it, "") }
        if (cleaned.none { it.contains(action) }) return "the branch for ${codes.first()} never calls '$action' (the action of $cmd)"
        return null
    }

    @Test fun theTableIsThePopulationTheRowMeasures() {
        val data = rows()
        // THE COUNT IS READ FROM THE HEADER, NOT TYPED HERE. Three populations were typed by a person in one day and
        // every one of them was wrong: a generator's pattern dropped a chord, the device row asserted a count that
        // would have refused a correct build, and this test's literal redded a build whose feature was fine. The
        // header and the rows are written by gen_keymap_defaults.py in one pass, so a header that disagrees with its
        // own rows is a hand-edited file - which is what this asserts, and it fails on exactly that.
        val header = table.readLines().first()
        val stated = Regex("# Keymap\\.DEFAULTS: (\\d+) single-chord bindings").find(header)?.groupValues?.get(1)?.toInt()
            ?: fail("the header must state the count it was generated with, as '# Keymap.DEFAULTS: <n> single-chord bindings': $header") as Nothing
        assertEquals("the header states $stated single-chord bindings but the file carries ${data.size} rows; regenerate it with tools/qa/gen_keymap_defaults.py",
            stated, data.size)
        for (r in data) {
            assertEquals("a row must carry four columns (chord, command id, router|editor, global|editor-scope): ${r.joinToString("\\t")}", 4, r.size)
            assertTrue("column 3 must be router or editor: ${r.joinToString("\\t")}", r[2] == "router" || r[2] == "editor")
            // THE SCOPE COLUMN IS GENERATED FROM Keymap.EDITOR_SCOPED, so a row cannot be written without one; what this
            // catches is a hand-edited table, and a table regenerated by an older generator that knew three columns.
            assertTrue("column 4 must be global or editor-scope: ${r.joinToString("\\t")}", r[3] == "global" || r[3] == "editor-scope")
        }
    }

    @Test fun everyDefaultChordReachesItsOwnCommand() {
        val bad = ArrayList<String>()
        for (r in rows()) {
            val (chord, cmd, where) = r
            val p = problem(chord, cmd, where)
            if (p == null) {
                if (chord in known) bad.add("$chord -> $cmd: listed as a known disagreement but it now agrees - remove its line from `known`")
                continue
            }
            if (chord !in known) bad.add("$chord -> $cmd ($where): $p")
            else assertNotNull("known disagreement for $chord has no reason", known[chord])
        }
        if (bad.isNotEmpty()) fail("default chords that do not reach their command:\n  " + bad.joinToString("\n  "))
    }

    /**
     * EVERY ROUTER ROW'S COMMAND ID IS SAID BY THE BRANCH THAT RUNS IT.
     *
     * The 50-chord row could not tell "the dispatcher ran it" from "a hand branch ran it" from "nothing ran": a
     * hand-implemented default logged `result=none` and stopped there, so the reading that proves a chord works was
     * the reading a dead chord gave. Each hand branch now emits `keymap run=<id>` - the dispatcher's own field shape.
     * This asserts the population: every command id the router table names is said by some branch. A chord with no
     * branch is an absence; a branch that says another chord's id is a wrong target. What it cannot see is the
     * argument a branch passes (`openPalette(FILES)` against `openPalette(COMMANDS)`), which is the device row's half.
     */
    @Test fun everyRouterCommandIsSaidByItsBranch() {
        val said = witnesses()
        val missing = rows().filter { it[2] == "router" }.map { it[1] }.filter { it !in said }
        assertTrue("router rows whose command id no keyRan() branch says: " + missing.joinToString(", "), missing.isEmpty())
    }

    /**
     * THE WITNESSES THE ROUTER WRITES, and only the ones in code.
     *
     * A keyRan(...) call is read for the string literals inside it. Comment lines are dropped first, because this
     * file's own prose carries `keyRan(id, via = "palette")` as an illustration of the shape a future witness might
     * take - and a scan of the raw text reads that "palette" as a witness, which is the same defect one level up: a
     * mention in a comment is not a branch. Dropping them changes no router row's population; it changes what the
     * new test below can see.
     */
    private fun witnesses(): Set<String> {
        val code = src.lines()
            .filterNot { l -> val t = l.trimStart(); t.startsWith("//") || t.startsWith("*") || t.startsWith("/*") }
            .joinToString("\n")
        return Regex("keyRan\\(").findAll(code).map { m ->
            var i = m.range.last + 1
            var depth = 1
            while (i < code.length && depth > 0) {
                if (code[i] == '(') depth++ else if (code[i] == ')') depth--
                i++
            }
            code.substring(m.range.last + 1, i - 1)
        }.flatMap { arg -> Regex("\"([^\"]+)\"").findAll(arg).map { it.groupValues[1] } }.toSet()
    }

    /**
     * A WITNESS MUST NAME A COMMAND THAT EXISTS.
     *
     * terminal.new and terminal.close were covered by `keyRan("term.new")` and `keyRan("term.close")` - strings that
     * are neither command ids nor palette command names. Every check in this file passed while neither command had a
     * witness at all: the population test below saw a literal, and the branch test saw an id-shaped string. runCmdId
     * accepts a cmdId, then a palette command's exact name, and otherwise says "Unknown command" - so a witness has to
     * be one of those two things, and a name that is neither is coverage that dispatches a toast.
     */
    @Test fun everyWitnessNamesACommandThatExists() {
        val ids = KeymapTest.handledIds()
        val labels = Regex("Cmd\\(\"([^\"]+)\"").findAll(src).map { it.groupValues[1] }.toSet()
        val bogus = witnesses().filter { w -> w !in ids && labels.none { it.equals(w, ignoreCase = true) } }
        assertTrue("keyRan() witnesses that name no command id and no palette command: " + bogus.joinToString(", "), bogus.isEmpty())
    }

    @Test fun theKnownDisagreementsAreStillDisagreements() {
        val stillBad = ArrayList<String>()
        for ((chord, reason) in known) {
            val row = rows().firstOrNull { it[0] == chord }
                ?: fail("the known disagreement '$chord' is not in keymap_defaults.txt any more - remove its line from `known`") as Nothing
            if (problem(row[0], row[1], row[2]) == null) stillBad.add("$chord now reaches its command - remove its line from `known` ($reason)")
        }
        if (stillBad.isNotEmpty()) fail(stillBad.joinToString("\n  "))
    }
}
