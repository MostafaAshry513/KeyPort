package app.keyport.ide

/** Find query with VS Code "selected field" behaviour: after reopening with a query, typing replaces it. */
class FindField {
    var text = ""
    /** The whole field is selected: typing, Backspace or a paste replaces it (Ctrl+A sets it, any caret move drops it). */
    var fresh = false

    /** Bar opened (Ctrl+F): an existing query counts as selected. */
    fun open(selection: String? = null) {
        if (!selection.isNullOrEmpty() && !selection.contains('\n')) text = selection
        fresh = text.isNotEmpty()
    }

    fun type(c: Char) { text = (if (fresh) "" else text) + c; fresh = false }
    fun backspace() { text = if (fresh) "" else TextOps.dropLastCodePoint(text); fresh = false }

    /** Ctrl+A: the whole field becomes the selection. */
    fun selectAll() { fresh = text.isNotEmpty() }
    /** Any caret move or Esc: nothing selected any more. */
    fun clearSelection() { fresh = false }
    /** Ctrl+C: the selection when there is one, otherwise the whole field (the caret sits at its end). */
    fun copyText(): String = text
    /** Ctrl+X: copy is the caller's job, the field empties. */
    fun cut() { text = ""; fresh = false }
    /** Ctrl+V: paste replaces a selected field and appends otherwise. */
    fun paste(s: String) { if (s.isEmpty()) return; text = (if (fresh) "" else text) + s; fresh = false }
}

/** pdb command line for the server terminal. Breakpoints are 0-based lines. */
object Pdb {
    fun command(dest: String, breakpoints: Collection<Int>): String {
        val sb = StringBuilder("python3 -m pdb")
        for (l in breakpoints) sb.append(" -c ").append(Tasks.shellQuote("b $dest:${l + 1}"))
        if (breakpoints.isNotEmpty()) sb.append(" -c continue")
        sb.append(' ').append(Tasks.shellQuote(dest))
        return sb.toString()
    }
}

object ScrollMath {
    /** New scroll offset that keeps the item at [index] (fixed [rowPx] tall) inside the viewport, or [value] when already visible. */
    fun keepInView(index: Int, rowPx: Int, value: Int, viewH: Int): Int {
        if (viewH <= 0) return value
        val top = index * rowPx
        val bottom = top + rowPx
        return when {
            top < value -> top
            bottom > value + viewH -> (bottom - viewH).coerceAtLeast(0)
            else -> value
        }
    }
}

/** First match at or after the caret (VS Code behaviour when the find bar opens): "1/2" when the caret is at the first of two. */
object TextOps {
    /** Removes the last code point, so an emoji (surrogate pair) is deleted as a whole. */
    fun dropLastCodePoint(s: String): String {
        if (s.isEmpty()) return s
        val n = if (s.length >= 2 && Character.isLowSurrogate(s[s.length - 1]) && Character.isHighSurrogate(s[s.length - 2])) 2 else 1
        return s.dropLast(n)
    }

    /** StringBuilder variant of [dropLastCodePoint]. */
    fun dropLastCodePoint(sb: StringBuilder) {
        if (sb.isEmpty()) return
        val n = if (sb.length >= 2 && Character.isLowSurrogate(sb[sb.length - 1]) && Character.isHighSurrogate(sb[sb.length - 2])) 2 else 1
        sb.setLength(sb.length - n)
    }
}

/** A CharSequence that throws once a deadline passes, so a backtracking regex cannot hold the UI thread. */
class DeadlineSeq(private val s: CharSequence, private val deadlineNanos: Long) : CharSequence {
    class Expired : RuntimeException()
    private var n = 0
    override val length: Int get() = s.length
    override fun get(index: Int): Char {
        if ((++n and 0x3FF) == 0 && System.nanoTime() > deadlineNanos) throw Expired()
        return s[index]
    }
    override fun subSequence(startIndex: Int, endIndex: Int): CharSequence = s.subSequence(startIndex, endIndex)
    override fun toString(): String = s.toString()
}

object FindIndex {
    /**
     * [count] is how many matches the scan enumerated. [truncated] says it stopped at a cap, so [count] is a floor and
     * not a total: a one-character needle in a large document has hundreds of thousands of matches, and materialising
     * them all on the UI thread is what the find bar must never do again (12 MB viewer, run 48225957126).
     */
    class R(val start: Int, val end: Int, val index: Int, val count: Int, val truncated: Boolean = false)

    /** Null when there is no match, the pattern is invalid, or the search takes longer than [budgetMs] (a runaway regex on the UI thread). */
    fun firstAtOrAfter(
        text: String, query: String, regex: Boolean, ignoreCase: Boolean, caret: Int,
        budgetMs: Long = 150, maxMatches: Int = Int.MAX_VALUE,
    ): R? = try {
        scan(DeadlineSeq(text, System.nanoTime() + budgetMs * 1_000_000L), query, regex, ignoreCase, caret, maxMatches)
    } catch (_: DeadlineSeq.Expired) { null }

    private fun scan(text: CharSequence, query: String, regex: Boolean, ignoreCase: Boolean, caret: Int, maxMatches: Int): R? {
        if (query.isEmpty()) return null
        val opts = if (ignoreCase) setOf(RegexOption.IGNORE_CASE) else emptySet()
        val re = try { if (regex) Regex(query, opts) else Regex(Regex.escape(query), opts) } catch (_: Exception) { return null }
        // Walked one match at a time, not collected into a list: the list was the cost.
        var count = 0
        var hit = -1
        var hitStart = -1
        var hitEnd = -1
        var firstStart = -1
        var firstEnd = -1
        var truncated = false
        for (m in re.findAll(text)) {
            if (m.range.last < m.range.first) continue
            // Only a match beyond the cap makes the count a floor: a document with exactly maxMatches is a total.
            if (count == maxMatches) { truncated = true; break }
            if (count == 0) { firstStart = m.range.first; firstEnd = m.range.last + 1 }
            if (hit < 0 && m.range.first >= caret) { hit = count; hitStart = m.range.first; hitEnd = m.range.last + 1 }
            count++
        }
        if (count == 0) return null
        return if (hit < 0) R(firstStart, firstEnd, 0, count, truncated)
        else R(hitStart, hitEnd, hit, count, truncated)
    }
}

/** Status line text. Pure so the layout of the line can be unit tested. */
object StatusLine {
    /**
     * Short windows: only what fits and matters, never blank.
     *
     * [crumbs] is the outline position, and it is the one field this renderer could not carry: a phone with the keyboard
     * up is either short or landscape, so the squeezed line is the line a reader actually sees while typing, and it said
     * nothing about where in the document the caret was. The crumb arrives ALREADY ELIDED by Breadcrumb.label's own cap -
     * this function has no fit budget of its own and does not get one here, so the caller passes a label it has already
     * shortened. Everything else on the line keeps its order and its place.
     */
    fun compact(language: String, cursor: String, problems: Int, remote: Boolean, readOnly: Boolean, encoding: String?, message: String = "", trunc: String? = null, crumbs: String = ""): String = buildString {
        append(language.ifEmpty { "Plain text" }).append("  ").append(cursor.ifEmpty { "Ln 1, Col 1" })
        if (crumbs.isNotEmpty()) append("  ").append(crumbs)
        if (problems > 0) append("  ").append(problems).append(" problems")
        if (remote) append("  remote")
        if (trunc != null) append("  ").append(trunc) else if (readOnly) append("  read-only")
        if (encoding != null) append("  ").append(encoding)
        if (message.isNotEmpty()) append("  ").append(message)
    }

    const val HINT = "Ctrl+P files  Ctrl+Shift+P commands  Ctrl+F find  Ctrl+G line  Ctrl+B tree  Ctrl+` terminal"

    fun text(
        language: String, cursor: String, crumbs: String, problems: Int, remote: Boolean,
        readOnly: Boolean, light: Boolean, encoding: String?, theme: String, hint: Boolean = true, message: String = "",
        trunc: String? = null,
    ): String = buildString {
        append(language).append("   ").append(cursor).append("   ")
        if (crumbs.isNotEmpty()) append(crumbs).append("   ")
        if (problems > 0) append(problems).append(" problems   ")
        if (remote) append("remote   ")
        if (trunc != null) append(trunc).append("   ") else if (readOnly) append("read-only   ") else if (light) append("light mode   ")
        if (encoding != null) append(encoding).append("   ")
        append(theme).append("   ")
        // A message about what just happened takes the hint's place: it is the one thing on this line the user
        // needs to read, and unlike a toast it stays long enough to be read and is in the accessibility tree.
        if (message.isNotEmpty()) append(message) else if (hint) append(HINT)
    }
}

/**
 * One machine-readable line per language-server outcome, so a QA row can read the outcome off logcat.
 *
 * Every outcome on the LSP paths is a toast, and a toast is invisible to a uiautomator dump: a red row could
 * only say "something did not work", which is how three device rows cost a full code read to explain. The line
 * says which outcome it was, where the caret was, and whether the caret was on an identifier at all.
 *
 * The shape is fixed, keys in this order, one line: op, result, caret0, word, uri, detail.
 * caret0 is what the server is sent - 0-based line and character - not the 1-based Ln/Col the status line shows.
 */
/**
 * WHAT A REFERENCES ROW SAYS.
 *
 * The list showed line and column and nothing else for a location inside the open document, and the file name only for a
 * location in another one - so four references in two files read as four anonymous lines, and the reader had to open each
 * one to find out where it was. Every row names its file now, the open document included, and the position keeps the same
 * one-based form the row always used.
 *
 * The name is the caller's: the row draws whatever it is given, so a caller that wants to disambiguate two files with the
 * same name can pass a longer name without this rule changing.
 */
object RefRows {
    fun label(file: String, line: Int, column: Int, serverCopy: Boolean = false): String =
        file + ":" + line + ":" + column + (if (serverCopy) " (server copy)" else "")
}

/**
 * WHICH LANGUAGE SERVER A DOCUMENT GETS, OR NONE - the decision [MainActivity.clientFor] acts on.
 *
 * PYTHON WAS SPELLED `null` AND SO WAS "NO SERVER AT ALL". clientFor read
 * `val lang = if (scope == "source.python") null else (if (remote) RemoteLangs.forScope(scope) else null)` and then
 * `if (lang == null) ensureLsp()` - so every local document that was not Python (Markdown, JavaScript, a Kotlin file)
 * was handed the PYTHON server: completion asked pylsp about a buffer that is not Python, and every language that is not
 * Python got Python's answers. The two questions are separate, and this is where they are separated, so a JVM test can
 * hold the rule without a device.
 *
 * Python is served by the bundled pylsp wherever the file lives, which is what hasLspFor already says: a remote .py file
 * is Python before it is remote. Everything else needs a server-side language server for its scope, and a document with
 * neither gets nothing - null here means "no server", never "Python".
 */
/**
 * WHETHER THE PROBLEMS ON SCREEN DESCRIBE THE TEXT ON SCREEN.
 *
 * The server publishes diagnostics with the version of the document they are about, and this app increments its own
 * version on every sync, so the two numbers can be compared: a published version below the sent one means the squiggles
 * and the problems list are about an older buffer. Until now nothing compared them, and a stale list is indistinguishable
 * from a current one - the same class as a count that reads like an answer because nothing says it is behind.
 *
 * A server that sends no version is not behind: null is "not stated", and guessing staleness from silence would put a
 * warning on every push from every server that omits the field.
 */
/**
 * THE FILES A REFERENCES ANSWER NAMES.
 *
 * The count used to be "the open document, plus every other file", which is right only while the open document has a
 * location of its own: a name used only in another file answered "1 location in 2 files" - the file it is not in, plus
 * the one it is. Every resolved site carries the key of the file it is in, so the count is the distinct set of those
 * keys, and the open document is in that set exactly when one of its own sites is.
 */
/**
 * WHICH PROBLEMS A QUICK FIX IS ASKED ABOUT, AND WHEN ONE CANNOT BE APPLIED.
 *
 * A code action is asked about a position, and the server needs the diagnostics it is fixing: sending none gets an empty
 * answer from a server that had fixes to offer. The problems that belong to a position are the ones whose range covers
 * its line - a squiggle spans the token, and the caret can sit anywhere in it.
 *
 * An action's edit can name files this app does not write from here. The rename command already refuses that shape and
 * names the files; a quick fix that wrote one file of a two-file fix would leave the code half-fixed, so the same
 * refusal applies and the sentence says why.
 */
object QuickFix {
    fun atLine(spans: List<Pair<Int, Int>>, line: Int): List<Int> =
        spans.mapIndexedNotNull { i, (from, to) -> if (line in from..to) i else null }

    fun refusal(otherFiles: List<String>): String? =
        if (otherFiles.isEmpty()) null
        else "This fix also changes " + otherFiles.joinToString(", ") + ", and a quick fix writes the open file only"
}

object RefFiles {
    fun count(fileKeys: List<String>): Int = fileKeys.toSet().size
}

/**
 * THE ORDER THE REFERENCES LIST IS DRAWN IN: the declaration first, then every other site by file, line and column.
 *
 * WHY THE DECLARATION IS NOT "THE FIRST FILE ALPHABETICALLY". The list was sorted by uri, which is a stable order and the
 * wrong one to read: with the definition in lib.py and the import and calls in app.py it drew app.py:1:17 above
 * lib.py:1:5. Measured on the box, on 3de8c648. A reader scans the declaration first, so the declaration is moved to the
 * front and everything else keeps the file/line/column order that makes two runs comparable line by line.
 *
 * THE CALLER DECIDES WHAT THE DECLARATION IS, and says so per site, because the rule here must not guess: a references
 * answer carries the declaration among its sites without marking it, so the position the server answered for
 * textDocument/definition is what the caller compares against. When there is no such answer every flag is false and this
 * degrades to the plain file/line/column order instead of inventing a declaration.
 *
 * INDICES, NOT LOCATIONS, so the rule is testable without a server, a document or an Android type: the four lists describe
 * one answer in the order it arrived, and what comes back is the order to draw.
 */
/**
 * WHY A LANGUAGE-SERVER ANSWER MAY NOT BE WRITTEN TO THE BUFFER, AND WHAT TO SAY INSTEAD.
 *
 * THE THREE WAYS AN ANSWER GOES OUT OF DATE ARE DIFFERENT FACTS, so they get different words rather than one "stale":
 *
 *  - the buffer moved under the request. The answer is about text the user has already changed, and the guard the
 *    commands already had (Fresh.ifUnchanged, a text comparison) catches exactly this.
 *  - the server holds an older copy. The sync that carries the buffer to the server can fail, and then every answer
 *    describes text the server last received - while the buffer itself never moved, so a text comparison passes. This is
 *    the case a buffer guard cannot see and the one that would have written a confidently wrong edit.
 *  - the server was handed newer text while the answer was on its way. Another command synced the same uri between the
 *    request and the apply, so the version recorded for that uri has moved past the one the answer was computed on.
 *
 * THE VERSIONS COME FROM THE CLIENT, because LSP has no acknowledgement for didChange: the only version this app can
 * compare is the one it last sent, which is what lspVersions holds. When either side is unknown this refuses nothing -
 * an unknown version is not evidence of staleness, and inventing one would refuse correct work.
 */
class ApplyRefusal(val token: String, val sentence: String)

/**
 * WHAT THE EDITOR SHOULD HOLD AFTER A documentHighlight REQUEST SETTLES.
 *
 * THREE OUTCOMES, THREE DIFFERENT THINGS TO DO, and the old code did one of them. The success path painted only if the
 * answer was still the newest request, which is right: a newer request owns the marks and blanking them would blink. The
 * failure path logged once and left the marks painted - on a word the buffer has moved past, which reads as "this name is
 * still here". The code said that itself, in the comment above the catch, and then kept them anyway.
 *
 * null means "leave the editor alone", not "no ranges": the difference between a request that lost the race and a request
 * that answered nothing is the whole point of keeping them apart.
 */
object Highlights {
    fun <T> after(answer: List<T>?, stillCurrent: Boolean, failed: Boolean): List<T>? = when {
        failed -> emptyList()
        !stillCurrent -> null
        else -> answer ?: emptyList()
    }
}

object LspApply {
    /**
     * WHAT A DISPLAYED ANSWER CARRIES WHEN THE SERVER THAT PRODUCED IT IS BEHIND THIS BUFFER.
     *
     * Per answer, not a banner: a warning that belongs to every answer teaches people to ignore warnings, and one that is
     * cleared by the next successful sync of ANY document cannot even say which answer it was about. An answer from a
     * server that is level with the buffer carries nothing at all.
     */
    fun note(behind: Boolean): String =
        if (behind) "  (language server behind: this answer describes older text)" else ""

    /**
     * WHY THIS IS A GUARD AND NOT A PATH, IN THE ORDER IT MATTERS.
     *
     * FIRST: the behind operand is a RACE GUARD, not a route a test can walk. It is true only when the server went stale
     * between the request and the write - a background sync that threw, or a server that went away - and nothing on adb
     * can time that window.
     *
     * SECOND: the reason is one line above every caller. lspPython calls lspSync immediately before f(...): if the text
     * changed since the last successful sync, the sync throws and the whole command is cancelled before this function is
     * reached, so there is no answer to refuse. If the text did not change, lspSync takes its unchanged-text early return
     * and calls noteLspSyncOk, which empties lspStale for this uri. Either way the state is level at the moment of asking,
     * which is what makes the three branches below rare rather than routine - the stale and moved ones included, since a
     * change during the round trip is what they describe and that round trip is milliseconds.
     *
     * THIRD: so this rule is held by LspApplyTest (nine cases) and deliberately NOT by a device row. A row here would
     * abstain forever, and a row that cannot reach its subject reports the same green as one that measured it. If a later
     * change widens the window on purpose - a delayed apply, a preview the user reads before confirming - the row becomes
     * possible then, and that is the moment to write it.
     */
    fun refusal(
        requestedVersion: Int?,
        currentVersion: Int?,
        serverBehind: Boolean,
        bufferUnchanged: Boolean,
        what: String,
        editedVersion: Int? = null,
    ): ApplyRefusal? = when {
        !bufferUnchanged -> ApplyRefusal("stale", "Not " + what + ": the file changed meanwhile. Run it again")
        serverBehind -> ApplyRefusal("behind",
            "Not " + what + ": the language server is on an older copy of this file, so this answer describes text that is " +
                "no longer here. Run it again")
        editedVersion != null && requestedVersion != null && editedVersion != requestedVersion ->
            ApplyRefusal("moved",
                "Not " + what + ": the server edited version " + editedVersion + " of this file and it is now at " +
                    requestedVersion + ", so the edit describes text that is no longer here. Run it again")
        requestedVersion != null && currentVersion != null && currentVersion != requestedVersion ->
            ApplyRefusal("moved",
                "Not " + what + ": the language server re-read this file while the answer was on its way. Run it again")
        else -> null
    }
}

object RefOrder {
    /**
     * HOW LONG FIND REFERENCES WAITS FOR THE DECLARATION BEFORE IT DRAWS WITHOUT IT.
     *
     * Measured on the server the APK installs (python-lsp-server 1.15.0, jedi 0.19.2), on the references fixture and on a
     * 601-line file: the definition answers in 0.9-1.4 ms once jedi is warm, and the references call it sits beside costs
     * 1.3-1.8 ms. So this deadline is three orders of magnitude above the answer it waits for, and still short enough that
     * a stalled server costs a reorder rather than a list. LspClient waits the deadline plus 500 ms before it gives up, so
     * the worst case this can add to the chord is 1.3 s, against 5 s when it shared the command's own timeout.
     */
    const val DECL_TIMEOUT_MS = 800L

    /** What the list's title says when the declaration did not answer in time: the order is by file, line and column. */
    fun orderNote(confirmed: Boolean): String =
        if (confirmed) "" else " (order by file, line, column: the definition did not answer)"

    fun order(isDeclaration: List<Boolean>, files: List<String>, lines: List<Int>, cols: List<Int>): List<Int> {
        require(files.size == lines.size && lines.size == cols.size && cols.size == isDeclaration.size) {
            "four lists describe one answer: flags=" + isDeclaration.size + " files=" + files.size +
                " lines=" + lines.size + " cols=" + cols.size
        }
        return files.indices.sortedWith(
            compareBy({ if (isDeclaration[it]) 0 else 1 }, { files[it] }, { lines[it] }, { cols[it] })
        )
    }
}

/**
 * WHICH PROBLEMS LIST THE CHROME MAY DRAW, AND FOR WHICH DOCUMENT.
 *
 * A tab switch does not re-check the file you switched to, so the problems list outlives the document that produced it.
 * The palette and the step key already ask whether the list is about the document in front of you (problemsDoc); the bar
 * and the status line drew problems.size raw, so after a switch they went on counting the previous file's problems beside
 * a different file's name until the next edit replaced the list. A number next to the wrong file is the same defect as a
 * count with no source, one screen over.
 *
 * Identity, not equality: two tabs can hold the same path, and the question is which document produced this list.
 * Generic over the item type so the rule is testable without the diagnostic model and its Android imports.
 */
object ProblemCount {
    fun <T> forDoc(list: List<T>, producedFor: Any?, shown: Any?): List<T> =
        if (shown != null && producedFor === shown) list else emptyList()

    /**
     * WHICH OF THREE THINGS THE LIST ON SCREEN IS, because "No problems" was answering all of them.
     *
     * A file that was never checked, a file whose list belongs to a tab the user has since left, and a file that was
     * checked and came back clean all drew the same empty palette with the same sentence. Only the third is a reading;
     * the other two are a sentence about a measurement that never happened. The state is separate from the list for that
     * reason: an empty list is the answer in one of the three cases and the absence of an answer in the other two.
     *
     * [remembered] is the list this document's uri still has from an earlier check - kept when the tab closed, so a
     * reopened file can say what was found last time instead of claiming it is clean.
     */
    enum class State { FRESH, LAST_CHECKED, NOT_CHECKED }

    fun state(producedFor: Any?, shown: Any?, remembered: Boolean): State = when {
        shown != null && producedFor === shown -> State.FRESH
        remembered -> State.LAST_CHECKED
        else -> State.NOT_CHECKED
    }
}

/**
 * WHAT A PROBLEMS ROW SAYS ABOUT WHERE ITS LIST CAME FROM.
 *
 * ProblemCount.state answers which of three things the list on screen is. This is the only place that turns the answer
 * into words, so the palette's rows and the palette's empty sentence cannot disagree about the same state - and so the
 * state has a caller at all: the rule was written and tested and read by nothing, which is a rule that cannot be wrong
 * because it never runs.
 *
 * THE LABEL SITS BEFORE THE FILE NAME AND THE POSITION, not after the message. A row is one line and a long message is
 * cut to fit it, so a label at the end is the part that disappears - and the label is the fact the row exists to carry.
 * Before the name is also where it means something when one list holds several files.
 */
object ProblemRows {
    /** The palette row's prefix: severity, then whether the list is a memory, then the file when there is more than one. */
    fun prefix(severity: Int, lastChecked: Boolean, fileName: String?): String =
        (if (severity == 1) "E " else "W ") +
            (if (lastChecked) "(last checked) " else "") +
            (if (fileName != null) fileName + ":" else "")

    /**
     * The sentence for an empty list.
     *
     * LAST_CHECKED cannot reach it - a remembered list is rows, and this is drawn only when there are none - but it is
     * answered here rather than folded into an else, so a fourth state is a compile error instead of a sentence that is
     * silently wrong.
     */
    /**
     * THE ORDER THE PALETTE READS IN WHEN THE CARET IS SOMEWHERE IN THE FILE: the first problem at or below the caret
     * line, then the ones after it, then the ones above it.
     *
     * The list was in file order, so a reader on line 40 of a 200-line file opened the panel on line 2 and had to scan
     * down past everything already read. Rotating rather than filtering keeps the whole list - a reader still wants the
     * ones above the caret - and keeps every row in file order inside the two halves, so the list is a cycle rather
     * than a sort and nothing moves between two openings at the same caret.
     *
     * Returns the INDICES into [lines], so the caller reorders whatever it holds beside the line numbers and the two
     * cannot come apart. An empty list and a caret past the last problem both fall back to file order.
     */
    fun fromCaret(lines: List<Int>, caretLine: Int): List<Int> {
        if (lines.isEmpty()) return emptyList()
        val first = lines.indexOfFirst { it >= caretLine }
        if (first <= 0) return lines.indices.toList()
        return lines.indices.toList().let { it.drop(first) + it.take(first) }
    }

    fun emptyNote(state: ProblemCount.State): String = when (state) {
        ProblemCount.State.FRESH -> "No problems"
        ProblemCount.State.LAST_CHECKED -> "No problems"
        ProblemCount.State.NOT_CHECKED -> "Not checked yet"
    }
}

/**
 * A file name out of a document uri, for a list that holds more than one file.
 *
 * THE URI IS DECODED BY THE CALLER, because the decode is the platform's and this stays testable: what is left is a
 * string shaped like `content://authority/document/primary:Documents/KpFlow/src/x.kt`, and the name is the last segment,
 * after the last ':' when the provider packs a path into its document id. Nothing here reaches a ContentResolver - a name
 * read with a query on every row is a panel that blocks on a provider to draw a label.
 */
object UriName {
    fun of(uri: String): String {
        val tail = uri.substringAfterLast('/')
        val named = tail.substringAfterLast(':')
        return named.ifEmpty { tail }.ifEmpty { uri }
    }
}

object LspFreshness {
    fun behind(published: Int?, sent: Int?): Boolean =
        published != null && sent != null && published < sent

    /**
     * THE BAR'S ONE QUESTION, AND IT HAS TWO ANSWERS THAT READ THE SAME ON SCREEN.
     *
     * A push that states an older version than the one this app sent is the server saying its list is behind. A sync that
     * threw is this app knowing the server's copy never moved - and then no push arrives at all, so the version it last
     * published still looks level with the one that was sent, and the bar went on reading "3 problems" about text the user
     * had already changed. The two are one sentence to whoever is reading the problems list, because they are one fact:
     * what is shown describes text that is no longer in the editor.
     *
     * Both operands are passed in rather than derived here, so this stays the rule and the activity stays the source of
     * the two facts it holds per uri.
     */
    fun barBehind(publishedBehind: Boolean, serverStale: Boolean): Boolean =
        publishedBehind || serverStale

    /** The problems label the chrome shows: the count, and one sentence when the list is behind the buffer. */
    fun label(count: Int, behind: Boolean, lastChecked: Boolean = false): String =
        (if (count > 0) count.toString() + " problems" else "") +
            (if (behind) (if (count > 0) " (server behind)" else "server behind") else "") +
            // A REMEMBERED LIST IS STILL A COUNT OF WHAT WAS FOUND, and saying so is the difference between "3 problems"
            // about this text and "3 problems" about the text this file had when it was last checked.
            (if (lastChecked && count > 0) " (last checked)" else "")
}

/**
 * THE VERSIONS EACH DOCUMENT'S DIAGNOSTICS WERE PUBLISHED AT, AND WHEN TO FORGET ONE.
 *
 * A closed document must stop being able to say anything: without forget(), a tab closed at version 9 and reopened at
 * version 1 kept its old entry, so the very first push of the new document could read as behind a buffer it had nothing
 * to do with. Keeping the map here rather than in the activity is what makes that testable - the rule is three lines,
 * and a JVM test holds all three.
 *
 * CONCURRENT, BECAUSE TWO THREADS OWN DIFFERENT HALVES OF IT. The server's pushes arrive on the LSP reader thread, which
 * calls note(); the chrome and the close path read it on the UI thread. A plain HashMap here would be the same defect as
 * a stale version - an intermittent wrong answer from a marker whose whole job is telling current from stale - and the
 * map beside it in the activity (lspDiags) is a ConcurrentHashMap for exactly this reason.
 */
class DiagBook {
    private val published = java.util.concurrent.ConcurrentHashMap<String, Int>()

    fun note(uri: String, version: Int?) {
        if (version == null) published.remove(uri) else published[uri] = version
    }

    fun publishedAt(uri: String): Int? = published[uri]

    fun forget(uri: String) {
        published.remove(uri)
    }

    fun behind(uri: String, sent: Int?): Boolean = LspFreshness.behind(published[uri], sent)
}

object LspTarget {
    const val PYTHON = "python"

    fun forDoc(scope: String?, remote: Boolean, remoteId: String?): String? = when {
        scope == "source.python" -> PYTHON
        remote -> remoteId
        else -> null
    }
}

object LspOutcome {
    const val TAG = "KeyPortLsp"

    fun line(op: String, result: String, line: Int, col: Int, uri: String, word: String? = null, detail: String? = null): String = buildString {
        append("op=").append(op)
        append(" result=").append(result)
        append(" caret0=").append(line).append(':').append(col)
        append(" word=").append(if (word.isNullOrEmpty()) "-" else word)
        append(" uri=").append(uri)
        // A detail carrying a newline would split the record into two lines and hide the second one from a grep.
        if (!detail.isNullOrEmpty()) append(" detail=").append(detail.replace('\n', ' ').replace('\r', ' '))
    }

    /**
     * The status-line counterpart: which site said what. Same tag and same gating as the rest, so one logcat
     * filter sees the language-server outcomes and the empty results alike.
     */
    /** The debugger's own line, in the same vocabulary: op=debug result=paused line=<n>, 1-based as pdb prints it. */
    fun debug(line: Int): String = "op=debug result=paused line=" + line

    fun status(id: String, msg: String): String =
        "op=status result=said id=" + id + " detail=" + msg.replace('\n', ' ').replace('\r', ' ')

    /**
     * The save path's record. Until this line existed, a Ctrl+S that never arrived and a save that wrote the text
     * from before an edit were the same evidence: nothing. Run 47745004117's PY4C red is exactly that pair - the
     * rename logged `op=rename result=ok ... edits=1` and the file came back with the mid-rename bytes - and no
     * line in logcat could say which of the two it was. [bytes] and [hash] are the text this save is about to
     * write; the caller adds `buffer=<len>/<hash>` on the line it writes back, so a save that wrote something
     * other than the tab's current text is visible as a difference rather than inferred from a file size.
     */
    fun save(stage: String, name: String, uri: String, bytes: Int, hash: Int): String =
        "op=save result=" + stage + " file=" + name + " bytes=" + bytes + " hash=" + hash + " uri=" + uri

    /**
     * The line a truncated tab writes the first time it swallows a keystroke - and only that once.
     *
     * The announcement itself is a toast, and a toast is invisible to a uiautomator dump: on run 48261630647 the row
     * that asserts it counted zero announcement nodes in all four dumps while the status line in the same dumps read
     * "read-only, first 1 of 14 MB", so the row could not tell "announced once" from "never announced". One line per
     * visit gives that assertion a channel. [alreadyAnnounced] is the whole subject of it: the second keystroke in the
     * same visit must return null, or a tab that speaks on every swallowed key would pass the row it should fail.
     */
    fun refuse(alreadyAnnounced: Boolean, name: String, line: Int, col: Int, note: String): String? =
        if (alreadyAnnounced) null else "op=refuse result=announced file=" + name + " caret0=" + line + ':' + col +
            " detail=" + note.replace('\n', ' ').replace('\r', ' ')

    private fun ident(c: Char) = c.isLetterOrDigit() || c == '_'

    /** Identifier at [col] on [line] (0-based, as sent to the server), or "" when the caret is on anything else. */
    fun wordAt(text: String, line: Int, col: Int): String {
        val l = text.split('\n').getOrNull(line) ?: return ""
        if (l.isEmpty()) return ""
        val c = col.coerceIn(0, l.length)
        // The caret sits between characters: take the character it is on, else the one just before it.
        val at = when {
            c < l.length && ident(l[c]) -> c
            c > 0 && ident(l[c - 1]) -> c - 1
            else -> return ""
        }
        var a = at
        var b = at + 1
        while (a > 0 && ident(l[a - 1])) a--
        while (b < l.length && ident(l[b])) b++
        return l.substring(a, b)
    }
}

/** What to do with an editor that holds text while no tab is open (Welcome off, or every tab closed). */
object OrphanText {
    enum class Act { NONE, CLEAR, ADOPT }
    /** Typed text with no document behind it must become a document: clearing it is silent data loss. */
    fun decide(hasDoc: Boolean, editorText: CharSequence): Act =
        if (hasDoc) Act.NONE else if (editorText.isEmpty()) Act.CLEAR else Act.ADOPT
}

/**
 * WHAT THE READER IS TOLD ABOUT THE LANGUAGE SERVER ITSELF, as three states rather than one silence.
 *
 * A server that never started, a server that started and then died, and a server that is running are three different
 * facts, and the app said the first as a toast at the moment a feature was asked for it, the second as nothing at all,
 * and the third as nothing at all. A death was therefore only visible as STALENESS - "these answers may be behind" -
 * which is true and is not the same sentence: staleness says the answers are old, a death says there will be no new
 * ones until something starts a server again.
 *
 * THE SENTENCE IS THE FIX AND NOT THE RECOVERY, because recovery already works: ensureLsp returns a client only while
 * isRunning, so a dead client is replaced on the next request and the open documents are re-synced by the new one. What
 * was missing is that nobody said so.
 *
 * RUNNING RETURNS NULL rather than a sentence, so a caller cannot print "the server is running" into a bar that exists
 * to carry problems - the absence of a message is the message.
 */
object LspServerState {
    enum class State { RUNNING, NOT_STARTED, STOPPED }

    /** The one sentence for [state], or null when there is nothing to say. */
    fun sentence(state: State, lang: String = "Python"): String? = when (state) {
        State.RUNNING -> null
        State.NOT_STARTED -> "$lang language server did not start"
        State.STOPPED -> "$lang language server stopped; the next request starts a new one"
    }
}
