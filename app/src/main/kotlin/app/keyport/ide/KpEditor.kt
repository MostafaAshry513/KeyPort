package app.keyport.ide

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.MotionEvent
import io.github.rosemoe.sora.event.ContentChangeEvent
import io.github.rosemoe.sora.event.SelectionChangeEvent
import io.github.rosemoe.sora.util.IntPair
import io.github.rosemoe.sora.widget.CodeEditor

/**
 * CodeEditor with extra carets. Sora's own cursor is the primary caret; [extras] holds the others.
 * Edits are replayed on all carets as one batch (one undo step). Any change that did not come from
 * here (tap, undo, other command) drops the extra carets.
 */
open class KpEditor(ctx: Context) : CodeEditor(ctx) {
    /** Called whenever the extra-caret list changes (the status bar shows the caret count). */
    var onExtrasChanged: (() -> Unit)? = null
    /** Alt+Click could not place or remove a caret: the message names the reason, so the host can say it. */
    var onCaretRefused: ((String) -> Unit)? = null
    /** Set when a snippet was inserted from the completion popup, so the activity can keep its tab-stop session. */
    var onSnippetInserted: ((SnippetSession) -> Unit)? = null
    var extras: List<Sel> = emptyList()

        private set(v) { field = v; onExtrasChanged?.invoke() }
    private var busy = false
    private val caretPaint = Paint().apply { color = 0xFFFFFFFF.toInt(); style = Paint.Style.FILL }
    private val selPaint = Paint().apply { color = 0x553574F0; style = Paint.Style.FILL }

    init {
        replaceComponent(io.github.rosemoe.sora.widget.component.EditorAutoCompletion::class.java, KpCompletionWindow(this))
        subscribeAlways(SelectionChangeEvent::class.java) { if (!busy) { clearExtras(); dropGoalX(); mcComposeReset?.invoke() } }
        subscribeAlways(ContentChangeEvent::class.java) { foldableCache = null; if (!busy) { clearExtras(); dropGoalX() } }
    }

    val active get() = extras.isNotEmpty()

    /** Bracket helpers (auto-close, type-over, pair backspace, surround, Enter between a pair). Kept apart from the multi-caret and selection-bar code: they only touch the primary caret. */
    var autoBrackets = true
    /** Scope of the open file, for knowing which text is a comment. */
    var bracketScope: () -> String? = { null }
    private var inBracketOp = false

    /** Text around the primary selection, whole lines, about 2000 chars each side: auto-close and pair backspace only need local context, so a large file is never scanned per keystroke. */
    private class Win(val s: String, val base: Int, val mask: BooleanArray)

    private fun bracketWin(from: Int, to: Int): Win? {
        val c = text
        val n = c.length
        val lo0 = (from - 2000).coerceAtLeast(0)
        val hi0 = (to + 2000).coerceAtMost(n)
        val lp = c.indexer.getCharPosition(lo0)
        val hp = c.indexer.getCharPosition(hi0)
        val lo = c.indexer.getCharIndex(lp.line, 0)
        val hi = c.indexer.getCharIndex(hp.line, c.getColumnCount(hp.line))
        if (hi - lo > 20_000) return null
        val str = c.subSequence(lo, hi).toString()
        val p = EditOps.commentPrefix(bracketScope())?.trim()
        return Win(str, lo, BracketTools.codeMask(str, if (p != null) listOf(p) else emptyList(), p == "//"))
    }

    /** True when the caret sits inside a string or comment (both neighbours are not code). */
    private fun inNonCode(w: Win, caret: Int): Boolean {
        val before = caret > 0 && !w.mask[caret - 1]
        val after = caret < w.s.length && !w.mask[caret]
        return before && after
    }

    private fun applyBracketEdit(e: TextEdit, base: Int) {
        inBracketOp = true
        try {
            val c = text
            c.beginBatchEdit()
            try { c.replace(base + e.start, base + e.end, e.insert) } finally { c.endBatchEdit() }
            val a = c.indexer.getCharPosition(base + e.selStart)
            val b = c.indexer.getCharPosition(base + e.selEnd)
            setSelectionRegion(a.line, a.column, b.line, b.column)
        } finally { inBracketOp = false }
    }

    private fun bracketCommit(s: CharSequence): Boolean {
        if (s.length != 1) return false
        val ch = s[0]
        if (ch !in "([{)]}\"'`\n") return false
        val cur = cursor
        val a0 = cur.left; val b0 = cur.right
        val w = bracketWin(a0, b0) ?: return false
        val a = a0 - w.base; val b = b0 - w.base
        if (ch == '\n') {
            if (cur.isSelected()) return false
            val e = BracketTools.enterBetween(w.s, a, IndentStyle.unit)
            if (e == null) return pythonBlockIndent() || braceBlockIndent()
            if (inNonCode(w, a)) return false
            applyBracketEdit(e, w.base); return true
        }
        if (cur.isSelected()) {
            if (inNonCode(w, a) && inNonCode(w, b)) return false
            val e = BracketTools.surround(w.s, a, b, ch) ?: return false
            applyBracketEdit(e, w.base); return true
        }
        // THE SKIP IS ASKED FOR BEFORE THE STRING CHECK, because a closing quote is typed from inside a string by
        // definition: inNonCode() is true there, so checking it first returned false and let the character through as a
        // literal, and every auto-inserted pair ended up with a second closer on top of it. Nothing else moves: the
        // skip needs the character after the caret to be the same one, and a caret anywhere else still inserts.
        BracketTools.typeOver(w.s, a, ch)?.let { applyBracketEdit(it, w.base); return true }
        if (inNonCode(w, a)) return false
        val e = BracketTools.autoClose(w.s, a, ch) ?: return false
        applyBracketEdit(e, w.base); return true
    }

    override fun commitText(text: CharSequence, applyAutoIndent: Boolean, applySymbolCompletion: Boolean) {
        // A chord such as Ctrl+Alt+] can reach the editor as a control character (U+001D) committed by the keyboard: never insert one over the selection.
        if (text.isNotEmpty() && text.all { it < ' ' && it != '\n' && it != '\t' }) return
        if (autoBrackets && !active && !inBracketOp && text.isNotEmpty() && bracketCommit(text)) return
        // Sora's own symbol pairing is off: the bracket helpers above are the only auto-close.
        super.commitText(text, applyAutoIndent, false)
    }

    /**
     * THE ENTER THAT OPENS A PYTHON BLOCK. Sora's newline copies the indentation of the line above, so `def f():` + Enter
     * put the body in the header's column and the user typed the unit by hand - four taps on a phone keyboard. The
     * decision is PythonIndent's, a pure function a JVM test can read; this finds the line the caret is on and applies it.
     *
     * Called from both ways Enter arrives: the soft keyboard's commitText, which reaches bracketCommit, and the hardware
     * key, which MainActivity sends to newline(). Returns true when it inserted the newline, so the caller leaves sora's
     * own newline alone.
     */
    fun pythonBlockIndent(): Boolean {
        if (bracketScope() != "source.python") return false
        val cur = cursor
        if (cur.isSelected()) return false
        val a0 = cur.left
        val w = bracketWin(a0, a0) ?: return false
        val a = a0 - w.base
        if (inNonCode(w, a)) return false
        val ls = w.s.lastIndexOf('\n', a - 1) + 1
        val ins = PythonIndent.afterEnter(w.s.substring(ls, a), IndentStyle.unit) ?: return false
        applyBracketEdit(TextEdit(a, a, ins, a + ins.length), w.base)
        return true
    }

    override fun deleteText() {
        if (autoBrackets && !active && !inBracketOp && !cursor.isSelected()) {
            val c0 = cursor.left
            // a pair is two neighbouring chars: skip the window work unless the char before the caret is an opener or quote
            val prev = if (c0 > 0) this.text[c0 - 1] else ' '
            if (prev in "([{\"'`") {
                val w = bracketWin(c0, c0)
                if (w != null) {
                    val e = BracketTools.backspace(w.s, c0 - w.base)
                    if (e != null && !inNonCode(w, c0 - w.base)) { applyBracketEdit(e, w.base); return }
                }
            }
        }
        super.deleteText()
    }

    override fun onFocusChanged(gainFocus: Boolean, direction: Int, previouslyFocusedRect: android.graphics.Rect?) {
        super.onFocusChanged(gainFocus, direction, previouslyFocusedRect)
        if (!gainFocus) mcComposeReset?.invoke()
    }

    fun clearExtras() {
        if (extras.isNotEmpty()) { extras = emptyList(); postInvalidate() }
    }

    /**
     * One caret per line the selection spans ([MultiOps.caretsPerLine]), at each line's first non-blank character. The
     * selection is consumed: the first line's caret becomes the primary and the rest become extras, so the very next
     * keystroke lands on every selected line. Returns how many carets are now placed - 0 or 1 means there was no block
     * to split, and the caller says so instead of leaving a caret somewhere the reader did not ask for.
     */
    fun caretsForSelectedLines(): Int {
        val c = cursor
        val offs = MultiOps.caretsPerLine(text.toString(), c.left, c.right)
        if (offs.size < 2) return offs.size
        guarded {
            setPrimary(Sel(offs[0], offs[0]))
            extras = offs.drop(1).map { Sel(it, it) }
        }
        postInvalidate()
        return offs.size
    }

    /** Direction of the primary selection after a keyboard move (Sora's cursor only knows left/right). */
    private var lastPrim: Sel? = null

    /**
     * The X a vertical move asked for, in the editor's own coordinates (what getCharOffsetX answers), kept in a field of
     * its own instead of being read back off the caret.
     *
     * THE CARET CANNOT CARRY IT. A caret that lands on a row shorter than the X it asked for is displayed at the row's
     * end - that is the only place it can be displayed - so the caret's own X on that row is the row's end, not the X
     * the reader asked for. Asking the next row "same X as the caret" then asks for the CLAMPED X, and every later row
     * inherits the short row's end: the reader walks down a column of ragged lines and never gets the column back.
     * Keeping the request here separates the two facts - where the caret is drawn, and where it was asked to be - so a
     * later row that is long enough puts the caret back on the exact X it started from.
     *
     * Null means no vertical move is in progress: the next Ctrl+Alt+Up/Down asks for the caret's own X. Every move that
     * is not a vertical one, and every edit, drops it ([dropGoalX]) - a goal column belongs to a run of vertical moves.
     */
    private var goalX: Float? = null

    /** The next vertical move starts a new goal column: whatever moved the caret, it was not Ctrl+Alt+Up/Down. */
    private fun dropGoalX() { goalX = null }

    private fun primary(): Sel {
        val c = cursor
        val lp = lastPrim
        if (lp != null && lp.start == c.left && lp.end == c.right) return lp
        return Sel(c.left, c.right)
    }

    private fun all(): List<Sel> = MultiOps.normalize(extras + primary())

    private inline fun guarded(f: () -> Unit) {
        busy = true
        try { f() } finally { busy = false }
    }

    private fun setPrimary(s: Sel) {
        val a = text.indexer.getCharPosition(s.anchor)
        val h = text.indexer.getCharPosition(s.head)
        setSelectionRegion(a.line, a.column, h.line, h.column)
    }

    /** Apply replacements to all carets; the former primary stays primary. */
    private fun applyReps(make: (String, List<Sel>) -> List<Rep>) {
        val content = text
        val str = content.toString()
        val sels = all()
        val prim = primary()
        val pIdx = sels.indexOfFirst { it.start <= prim.start && prim.end <= it.end }.coerceAtLeast(0)
        val reps = make(str, sels)
        if (reps.isEmpty()) return
        val (_, carets) = MultiOps.apply(str, reps)
        guarded {
            content.beginBatchEdit()
            try {
                for (r in reps.asReversed()) content.replace(r.start, r.end, r.text)
            } finally { content.endBatchEdit() }
            val newSels = carets.map { Sel(it, it) }
            val pi = pIdx.coerceAtMost(newSels.size - 1)
            setPrimary(newSels[pi])
            extras = newSels.filterIndexed { i, _ -> i != pi }
            ensureSelectionVisible()
        }
        postInvalidate()
    }

    /** True when any caret holds a non-empty selection. */
    fun anySelection(): Boolean = all().any { !it.empty }

    fun type(s: String) = applyReps { _, sels -> MultiOps.typed(sels, s) }
    fun backspace() = applyReps { t, sels -> MultiOps.backspace(t, sels) }
    fun deleteForward() = applyReps { t, sels -> MultiOps.deleteForward(t, sels) }

    /**
     * Edit: Insert Line Above / Below at every caret - [InsertLineAll.plan] opens one line per caret's own line with
     * that line's indentation and says where each caret ends up; this applies the edits in reverse in one batch (one
     * undo) and restores the caret set. Returns false when there is nothing to do.
     */
    fun insertLineAll(below: Boolean): Boolean {
        val t = text
        val plan = InsertLineAll.plan(t.toString(), all(), below)
        if (plan.reps.isEmpty()) return false
        guarded {
            t.beginBatchEdit()
            try {
                for (r in plan.reps.asReversed()) t.replace(r.start, r.end, r.text)
            } finally {
                t.endBatchEdit()
            }
            setPrimary(plan.carets[0])
            extras = plan.carets.drop(1)
        }
        postInvalidate()
        return true
    }

    /**
     * Edit: Toggle Line Comment at every caret - [CommentAll.plan] decides the edits over the union of the lines any
     * caret touches (all commented -> uncomment, else comment at the shallowest indentation) and where each caret ends
     * up; this applies them in reverse in one batch, one undo, and restores the caret set. Returns false when there was
     * nothing to comment (every touched line is blank).
     */
    fun commentAll(prefix: String): Boolean {
        val t = text
        val plan = CommentAll.plan(t.toString(), all(), prefix)
        if (plan.reps.isEmpty()) return false
        guarded {
            t.beginBatchEdit()
            try {
                for (r in plan.reps.asReversed()) t.replace(r.start, r.end, r.text)
            } finally {
                t.endBatchEdit()
            }
            setPrimary(plan.carets[0])
            extras = plan.carets.drop(1)
        }
        postInvalidate()
        return true
    }

    /**
     * Edit: Indent / Outdent at every caret - [IndentAll.plan] decides the edits for every line any caret touches and
     * where each caret ends up; this applies them as one batch (one undo) and restores the caret set. The primary stays
     * the primary, so the single-caret readers in the editor keep working after the batch. Returns false when there was
     * nothing to do (an empty document, or every line already at column 0 for an outdent).
     */
    fun indentAll(out: Boolean): Boolean {
        val t = text
        val plan = IndentAll.plan(t.toString(), all(), IndentStyle.unit, out) { IndentStyle.outdentChars(it) }
        if (plan.reps.isEmpty()) return false
        guarded {
            t.beginBatchEdit()
            try {
                for (r in plan.reps.asReversed()) t.replace(r.start, r.end, r.text)
            } finally {
                t.endBatchEdit()
            }
            setPrimary(plan.carets[0])
            extras = plan.carets.drop(1)
        }
        postInvalidate()
        return true
    }

    /**
     * Edit: Move Line Up/Down at every caret. [LineMove] decides the ordering (a block of adjacent lines travels as one, runs
     * separated by untouched lines move independently, and the edges refuse); this applies the result as one replacement and puts
     * each caret on the line its text went to.
     *
     * THE CARET FOLLOWS ITS TEXT, not its line number: after a move the reader expects to be on the same characters they were on.
     * A selection spanning lines moves with its first line, which is where its anchor is.
     */
    fun moveLinesAll(down: Boolean): Boolean {
        val t = text
        val total = t.lineCount
        // A FILE THAT ENDS WITH A NEWLINE HAS AN EMPTY LAST LINE, and that empty line is not a line anyone moves: swapping the last
        // real line "down" into it would leave the blank in the middle of the text. The plan is given only the real lines, and the
        // empty one is never touched.
        val lastReal = if (total > 1 && t.getLineString(total - 1).isEmpty()) total - 2 else total - 1
        if (lastReal < 0) return false
        val lines = (0..lastReal).map { t.getLineString(it) }
        val carets = all()
        val moving = carets.flatMap { s ->
            val a = t.indexer.getCharPosition(s.start).line.coerceIn(0, lastReal)
            val b = t.indexer.getCharPosition(s.end).line.coerceIn(0, lastReal)
            (a..b).toList()
        }.toSet()
        val plan = LineMove.plan(lines, moving, down)
        if (!plan.changed) {
            onCaretRefused?.invoke(if (down) "The last line cannot move down" else "The first line cannot move up")
            return false
        }
        // A MOVE TOUCHES ITS NEIGHBOUR TOO: the line the block swapped with is part of the replacement, or the swap would write one
        // line twice and drop the one that moved out of the span.
        val from = if (down) moving.min() else maxOf(moving.min() - 1, 0)
        val to = if (down) minOf(moving.max() + 1, lastReal) else moving.max()
        val joined = plan.lines.subList(from, to + 1).joinToString("\n")
        val anchors = carets.map { t.indexer.getCharPosition(it.start) to t.indexer.getCharPosition(it.end) }
        guarded {
            t.beginBatchEdit()
            try {
                t.replace(from, 0, to, t.getLineString(to).length, joined)
            } finally {
                t.endBatchEdit()
            }
            val placed = anchors.map { (a, b) ->
                val la = plan.moved[a.line] ?: a.line
                val lb = plan.moved[b.line] ?: b.line
                (la to a.column.coerceAtMost(t.getColumnCount(la))) to (lb to b.column.coerceAtMost(t.getColumnCount(lb)))
            }
            val first = placed.first()
            setSelectionRegion(first.first.first, first.first.second, first.second.first, first.second.second)
            extras = placed.drop(1).map { Sel(t.indexer.getCharIndex(it.first.first, it.first.second), t.indexer.getCharIndex(it.second.first, it.second.second)) }
            ensureSelectionVisible()
        }
        postInvalidate()
        return true
    }

    /**
     * Edit: Duplicate Line - a copy of each caret's line, right below it, at every caret, in one undo step.
     *
     * [MultiOps.duplicateLineReps] decides where each copy goes (after its own line, once per distinct line); the carets stay where
     * they were, which is the honest outcome of an insertion - the copy is below, and the reader can move down to it.
     */
    fun duplicateLinesAll() = applyReps { t, sels -> MultiOps.duplicateLineReps(t, sels.map { it.start }) }

    /**
     * Edit: Delete Line - delete the line each caret is on, at every caret, in one undo step.
     *
     * With one caret this is the same deletion the editor always made; with several, [MultiOps.deleteLineReps] answers one rep per
     * DISTINCT line, so two carets on one line cannot remove two lines. The carets are placed after the edit by [applyReps], which
     * keeps the primary where the reader left it.
     */
    fun deleteLinesAll() = applyReps { t, sels -> MultiOps.deleteLineReps(t, sels.map { it.start }) }

    /** Ctrl+Backspace / Ctrl+Delete: the word step Ctrl+Left/Right move by, deleting at every caret in one undo step. */
    fun deleteWord(back: Boolean) = applyReps { t, sels ->
        if (back) MultiOps.deleteWordBack(t, sels) else MultiOps.deleteWordForward(t, sels)
    }

    /** Edit: Delete to End of Line - each caret removes the rest of its line (not the line break), one undo step. */
    fun deleteToLineEnd() = applyReps { t, sels -> MultiOps.deleteToLineEnd(t, sels) }

    /** Edit: Delete to Start of Line - each caret removes its line's text before it (not the line break), one undo step. */
    fun deleteToLineStart() = applyReps { t, sels -> MultiOps.deleteToLineStart(t, sels) }

    /**
     * Case transforms at every caret: each caret's selection is transformed, or with no selection the word under that
     * caret ([MultiOps.wordAt]); overlapping targets normalize to one rep, every changed word is one undo batch, and
     * the carets land after their transformed words (applyReps's usual placement). Mode: 0 upper, 1 lower, 2 toggle,
     * 3 capitalize each word.
     */
    fun transformCaseAll(mode: Int) = applyReps { t, sels ->
        val targets = MultiOps.normalize(sels.map { s ->
            if (!s.empty) s else {
                val r = MultiOps.wordAt(t, s.start)
                if (r != null) Sel(r.first, r.second) else s
            }
        }).filter { !it.empty }
        targets.map { s ->
            val sel = t.substring(s.start, s.end)
            val out = when (mode) {
                0 -> sel.uppercase()
                1 -> sel.lowercase()
                2 -> EditOps.toggleCaseText(sel)
                else -> EditOps.capitalizeWordsText(sel)
            }
            Rep(s.start, s.end, out)
        }
    }

    /**
     * Token transforms (Base64/URL/JSON escape) at every caret: each caret's selection or its word is transformed; the
     * input is transformed BEFORE any edit, so one invalid target (a bad Base64 decode, say) returns false and changes
     * nothing anywhere. Overlapping words normalize to one rep; [applyReps] does the one-batch replace and caret
     * placement.
     */
    fun transformTokenAll(f: (String) -> String?): Boolean {
        val str = text.toString()
        val targets = MultiOps.normalize(all().map { s ->
            if (!s.empty) s else {
                val r = MultiOps.wordAt(str, s.start)
                if (r != null) Sel(r.first, r.second) else s
            }
        }).filter { !it.empty }
        if (targets.isEmpty()) return false
        val reps = targets.map { s ->
            val out = f(str.substring(s.start, s.end)) ?: return false
            Rep(s.start, s.end, out)
        }
        applyReps { _, _ -> reps }
        return true
    }

    /** Edit: Delete to End of File - each caret removes everything after it, one undo step. */
    fun deleteToFileEnd() = applyReps { t, sels -> MultiOps.deleteToFileEnd(t, sels) }

    /** Edit: Delete to Start of File - each caret removes everything before it, one undo step. */
    fun deleteToFileStart() = applyReps { t, sels -> MultiOps.deleteToFileStart(t, sels) }

    /**
     * Go: Go to Start of File / Go to End of File - the two ends of the document, reached from the palette on a phone
     * with no Home/End key. Start puts the caret at 0:0; End puts it after the last character of the last line (0:0 of
     * the empty line a trailing newline leaves, which is where typing would continue), and both scroll it into view.
     */
    fun gotoFileStart() {
        jumpToLine(0)
        setSelectionRegion(0, 0, 0, 0)
        ensureSelectionVisible()
    }

    fun gotoFileEnd() {
        val last = text.lineCount - 1
        val col = text.getColumnCount(last)
        jumpToLine(last)
        setSelectionRegion(last, col, last, col)
        ensureSelectionVisible()
    }

    /**
     * Go: Next/Previous Blank Line - move to the start of the next empty or whitespace-only line below/above the
     * caret's line, via [LineNav.blankLine]. The selection collapses there and the target is scrolled into view;
     * false when there is no such line, leaving the caret where it was.
     */
    fun gotoBlankLine(down: Boolean): Boolean {
        val off = LineNav.blankLine(text.toString(), cursor.left, down) ?: return false
        val p = text.indexer.getCharPosition(off)
        jumpToLine(p.line)
        setSelectionRegion(p.line, 0, p.line, 0)
        ensureSelectionVisible()
        return true
    }
    /**
     * ENTER AFTER AN OPENING BRACE INDENTS ONE UNIT, in the languages BraceIndent names.
     *
     * The soft keyboard and a hardware keyboard both reach this: the newline key calls it, and commitText's '\n' asks it
     * after enterBetween declined, which is the case a lone `{` at the end of a line produces. False means the caller
     * falls through to the plain newline, so a language this does not cover keeps the behaviour it had.
     */
    fun braceBlockIndent(): Boolean {
        if (!BraceIndent.indents(bracketScope())) return false
        val cur = cursor
        if (cur.isSelected()) return false
        val a0 = cur.left
        val w = bracketWin(a0, a0) ?: return false
        val a = a0 - w.base
        if (inNonCode(w, a)) return false
        val ls = w.s.lastIndexOf('\n', a - 1) + 1
        val le = w.s.indexOf('\n', a).let { if (it < 0) w.s.length else it }
        var last: Char? = null
        var i = a - 1
        while (i >= ls) { if (w.mask[i]) { last = w.s[i]; break }; i-- }
        var next: Char? = null
        i = a
        while (i < le) { if (w.mask[i]) { next = w.s[i]; break }; i++ }
        val indent = w.s.substring(ls, a).takeWhile { it == ' ' || it == '\t' }
        val ins = BraceIndent.afterEnter(indent, last, next, IndentStyle.unit) ?: return false
        applyBracketEdit(TextEdit(a, a, ins, a + ins.length), w.base)
        return true
    }

    fun newline() = applyReps { t, sels -> MultiOps.newline(t, sels) }
    fun paste(clip: String) = applyReps { _, sels -> MultiOps.paste(sels, clip) }

    /**
     * Ctrl+Left / Ctrl+Right: the same move as the plain arrow, one WORD at a time, for every caret.
     *
     * IT GOES THROUGH THE SAME PATH ON PURPOSE. move() already knows how to collapse a selection, how to extend one from
     * its anchor, and how to move every extra caret with the primary - a separate word-move loop would have to answer all
     * three again and would answer them differently within a week. All this does is hand move() a different step.
     */
    fun moveWord(key: Char, extend: Boolean) {
        // A horizontal move ends the vertical run: the next Ctrl+Alt+Up/Down asks for the caret's own X.
        dropGoalX()
        val str = text.toString()
        val step: (Int) -> Int = if (key == 'L') { off -> MultiOps.wordLeft(str, off) } else { off -> MultiOps.wordRight(str, off) }
        val sels = MultiOps.move(str, all(), key, extend, step = step)
        val prim = primary()
        val moved = MultiOps.move(str, listOf(prim), key, extend, step = step).first()
        guarded {
            setPrimary(moved)
            lastPrim = moved
            extras = sels.filter { !(it.start == moved.start && it.end == moved.end) }
            ensureSelectionVisible()
        }
        postInvalidate()
    }

    fun move(key: Char, extend: Boolean) {
        // A horizontal move ends the vertical run: the next Ctrl+Alt+Up/Down asks for the caret's own X.
        dropGoalX()
        val str = text.toString()
        // ARROWS MOVE VISUALLY ON A LINE THAT CARRIES RIGHT-TO-LEFT TEXT, and logically everywhere else. Sora's cursor
        // already knows how to do the visual step (Cursor.getLeftOf/getRightOf go through android.text.Selection over a
        // bidi Layout), but this path is the one that runs while several carets are active - the single-caret path goes
        // through Sora's own handler - so it has to ask for the same thing or the two modes disagree about what Left
        // means on the same line.
        val step: ((Int) -> Int)? = if (key == 'L' || key == 'R') { off -> arrowStep(off, key, str) } else null
        // AND COLLAPSING A SELECTION ASKS THE LAYOUT TOO. A bare arrow with a selection does not step from the caret, it
        // keeps one END of the selection - and on the same line the end that is left on screen is not the end that is
        // earlier in the string, so the logical rule moved the caret the wrong way. Same answerer, different question.
        val edge: ((Int, Int, Char) -> Int)? = if (key == 'L' || key == 'R') { a, b, k -> visualEdge(a, b, k) } else null
        val sels = MultiOps.move(str, all(), key, extend, edge, step)
        val prim = primary()
        val moved = MultiOps.move(str, listOf(prim), key, extend, edge, step).first()
        guarded {
            setPrimary(moved)
            lastPrim = moved
            extras = sels.filter { !(it.start == moved.start && it.end == moved.end) }
            ensureSelectionVisible()
        }
        postInvalidate()
    }

    /**
     * One arrow step for [off]: visually when the caret's line carries right-to-left text, logically otherwise.
     *
     * The visual step is the editor's own - Cursor.getLeftOf/getRightOf, which lay the line out bidi and move inside it -
     * so this only decides WHICH of the two to ask. mayNeedBidi() is the line's own answer (ContentLine counts the
     * characters that affect direction), so a Latin line pays one boolean and never touches a Layout.
     */
    /**
     * Which end of the selection [a]..[b] a bare [key] keeps: the one on the side the reader pressed.
     *
     * THE LINE'S OWN X, NOT THE STRING'S ORDER. getCharOffsetX already answers where a character sits horizontally (it
     * is what offsetAtSameX reads), so this is two lookups and no scan. A line that cannot carry bidi text never asks:
     * mayNeedBidi() is one boolean, and on such a line the earlier offset IS the left one.
     *
     * A selection spanning two lines keeps the logical end. The two ends are then on different rows and their X does not
     * order them - the earlier one is above, not left - so the logical answer is the honest one there.
     */
    private fun visualEdge(a: Int, b: Int, key: Char): Int {
        val pa = text.indexer.getCharPosition(a)
        val pb = text.indexer.getCharPosition(b)
        val logical = if (key == 'L') a else b
        if (pa.line != pb.line) return logical
        if (!text.getLine(pa.line).mayNeedBidi()) return logical
        val xa = getCharOffsetX(pa.line, pa.column)
        val xb = getCharOffsetX(pb.line, pb.column)
        if (xa == xb) return logical
        val left = if (xa < xb) a else b
        return if (key == 'L') left else if (left == a) b else a
    }

    private fun arrowStep(off: Int, key: Char, str: String): Int {
        val at = text.indexer.getCharPosition(off)
        if (!text.getLine(at.line).mayNeedBidi()) return if (key == 'L') MultiOps.prevCp(str, off) else MultiOps.nextCp(str, off)
        val packed = IntPair.pack(at.line, at.column)
        val next = if (key == 'L') cursor.getLeftOf(packed) else cursor.getRightOf(packed)
        return text.indexer.getCharIndex(IntPair.getFirst(next), IntPair.getSecond(next))
    }

    /** Extra carets must never sit in a hidden (folded) line: drop the ones a fold just swallowed. */
    fun dropHiddenExtras() {
        val fl = layout as? FoldingLayout ?: return
        if (extras.isEmpty()) return
        val kept = extras.filter { s -> !fl.isHidden(text.indexer.getCharPosition(s.start).line) && !fl.isHidden(text.indexer.getCharPosition(s.end).line) }
        if (kept.size != extras.size) { extras = kept; postInvalidate() }
    }

    fun addCaretLine(down: Boolean) {
        val str = text.toString()
        val fl = layout as? FoldingLayout
        // THE NEW CARET STAYS UNDER THE ONE IT CAME FROM, NOT AT THE SAME LOGICAL COLUMN. On a line carrying
        // right-to-left text those are two different places - column 3 of an Arabic line can be the fifth character
        // from the left - so the line is asked for the position at the same X, the way the arrow keys already ask for
        // a visual step. MultiOps clamps whatever this answers into the target line.
        var cur = all()
        // THE X IS THE ONE THE RUN OF VERTICAL MOVES ASKED FOR, NOT THE ONE THE CARET HAPPENS TO SIT AT. A caret that
        // landed on a short row sits at that row's end, so reading its X back would turn one short row into the column
        // for every row below it. [goalX] holds the request across those rows; the caret's own X is only the start of a
        // new run. See the field's comment.
        val ref = (if (down) cur.maxByOrNull { it.head } else cur.minByOrNull { it.head }) ?: return
        val wantX = goalX ?: run {
            val rp = text.indexer.getCharPosition(ref.head)
            getCharOffsetX(rp.line, rp.column)
        }
        val sameX: (Int, Int) -> Int = { r, ns -> offsetAtSameX(r, ns, wantX) }
        var n = MultiOps.addLine(str, cur, down, sameX)
        // Skip folded lines: the new caret lands on the next visible line, the fold stays collapsed.
        var guard = 0
        while (n != null && fl != null && fl.isHidden(text.indexer.getCharPosition(n.start).line) && guard++ < 10000) {
            cur = cur + n
            n = MultiOps.addLine(str, cur, down, sameX)
        }
        n ?: return
        // Only a move that happened starts a run: a Ctrl+Alt+Down at the last line leaves the next one free to ask for
        // the caret's own X again.
        goalX = wantX
        guarded { extras = extras + primary(); setPrimary(n) }
        postInvalidate()
    }

    /**
     * The offset on the line starting at [targetStart] that sits at [wantX]: what "one line down" means to a reader
     * when the line does not run left to right.
     *
     * [wantX] IS HANDED IN, NOT READ OFF [refOff]. The X a vertical move asked for is not the X the reference caret is
     * drawn at once a short row has clamped it - the caret sits at that row's end - so the caller keeps the request in
     * [goalX] and passes it here. [refOff] still answers the fallback COLUMN (caretOnLine's) and the line check.
     *
     * IT IS THE LAYOUT'S OWN HIT TEST, NOT A SCAN. The first cut walked every column of the target line and compared
     * X positions, which cost the whole line per keystroke and so needed a cap: over 400 columns it fell back to the
     * logical column, silently, and that is the defect this method exists to remove - a minified file or a long string
     * literal is exactly where a reader would meet it. The layout already answers "which character is at this X" on a
     * row, bidi included, in a binary search over the row's own offsets (TextRow.getIndexForCursorOffset), so there is
     * nothing to cap. The coordinates are the layout's: the editor's view X minus the text-region offset, plus the
     * scroll.
     *
     * THREE THINGS THE LAYOUT CANNOT ANSWER, AND ALL THREE KEEP THE CARET'S COLUMN (CaretGeometry.caretOnLine's
     * fallback): there is no layout yet; the row it named is not the target line; and the x is not on that row at all.
     * The third is the one that was wrong. A row 98 wide answers "the position after the last character" when asked
     * about x=115, and on a SHORTER row that answer is past the column the caret came from, so a caret at column 5 of
     * abcdef came back at column 6 - offset 13 where 12 is correct. There is no x=115 on that row; what the row said was
     * that it had ended. See CaretGeometry.xInsideRow.
     */
    private fun offsetAtSameX(refOff: Int, targetStart: Int, wantX: Float): Int {
        val r = text.indexer.getCharPosition(refOff)
        val t = text.indexer.getCharPosition(targetStart)
        if (r.line == t.line) return targetStart
        val lay = layout
        val len = text.getColumnCount(t.line)
        return CaretGeometry.caretOnLine(r.column, targetStart, len) {
            // null is a real state here: the layout is asked for the column at the requested X on the target
            // line, and there is no layout to ask before the first measure or while one is being replaced. The caller
            // then keeps the column rather than jumping to the start of the line - see CaretGeometry.caretOnLine.
            if (lay == null) null else {
                val region = measureTextRegionOffset()
                val x = wantX - region + offsetX
                // THE TARGET ROW'S OWN END, in the coordinates the hit test is asked in: the same lookup the reference
                // x came from, at the position after the row's last character. No scan, no second metric source.
                val rowEnd = getCharOffsetX(t.line, len) - region + offsetX
                // THE ROW'S MIDDLE, NOT ITS BOTTOM EDGE. getCharLayoutOffset answers the row's BOTTOM, and
                // getCharPositionForLayoutOffset divides that y by the row height - so asking at the line's bottom edge
                // is asking at the boundary with the line BELOW it, which the line check then rejects, and the caret
                // kept its column. On every line but the last, that is: there the division is clamped back onto the
                // last line and the answer looked right, which is why a two-line file cannot see this and a three-line
                // one can.
                val y = getCharOffsetY(t.line, 0) + offsetY - rowHeight / 2f
                val packed = lay.getCharPositionForLayoutOffset(x, y)
                if (IntPair.getFirst(packed) != t.line) null
                else if (!CaretGeometry.xInsideRow(x, rowEnd)) null
                else IntPair.getSecond(packed)
            }
        }
    }

    /**
     * Alt+Click at [offset]: add an extra caret there or remove the caret already there. The primary caret is the one
     * Sora's cursor reports to every single-caret reader, so placing an extra caret leaves it untouched; removing the
     * primary promotes a surviving caret. A refusal names its reason through [onCaretRefused] and changes nothing.
     */
    fun toggleCaret(offset: Int): Boolean {
        val prim = primary()
        return when (val result = MultiOps.toggleCaret(text.toString(), prim, extras, offset)) {
            is CaretToggle.Refused -> {
                onCaretRefused?.invoke(result.reason)
                false
            }
            is CaretToggle.Changed -> {
                guarded {
                    extras = result.extras
                    if (result.primary != prim) setPrimary(result.primary)
                }
                postInvalidate()
                true
            }
        }
    }

    /** The offset under a view point, clamped to the document, for Alt+Click's hit test. */
    private fun offsetAt(x: Float, y: Float): Int? {
        if (text.lineCount == 0) return null
        val hit = getPointPositionOnScreen(x, y)
        val line = IntPair.getFirst(hit).coerceIn(0, text.lineCount - 1)
        val column = IntPair.getSecond(hit).coerceIn(0, text.getColumnCount(line))
        return text.indexer.getCharIndex(line, column)
    }

    /**
     * Edit: Shrink Selection - the step back down [ExpandSelection]'s ladder, applied the same way [expandSelection] applies a
     * step up. False means there was nothing to give back: no selection at all, or already a bare caret.
     */
    fun shrinkSelection(): Boolean {
        val str = text.toString()
        val sel = primary()
        val scope = (tag as? Doc)?.scope
        val p = EditOps.commentPrefix(scope)?.trim()
        val mask = BracketTools.codeMask(str, if (p != null) listOf(p) else emptyList(), p == "//")
        val prev = ExpandSelection.previous(str, sel, mask)
        if (prev == null) {
            onCaretRefused?.invoke("Nothing is selected to shrink")
            return false
        }
        val a = text.indexer.getCharPosition(prev.start)
        val b = text.indexer.getCharPosition(prev.end)
        setSelectionRegion(a.line, a.column, b.line, b.column)
        ensureSelectionVisible()
        postInvalidate()
        return true
    }

    /**
     * Edit: Expand Selection - grow the selection to the next containing thing: word, bracket pair, line, document.
     *
     * The decision is [ExpandSelection]'s (pure, and tested without an editor); this only applies it and says when there is
     * nothing left to grow into, since a command that silently stops is indistinguishable from a key that never arrived.
     */
    fun expandSelection(): Boolean {
        val str = text.toString()
        val sel = primary()
        val scope = (tag as? Doc)?.scope
        val p = EditOps.commentPrefix(scope)?.trim()
        val mask = BracketTools.codeMask(str, if (p != null) listOf(p) else emptyList(), p == "//")
        val next = ExpandSelection.next(str, sel, mask)
        if (next == null) {
            onCaretRefused?.invoke("The selection already covers the whole file")
            return false
        }
        val a = text.indexer.getCharPosition(next.start)
        val b = text.indexer.getCharPosition(next.end)
        setSelectionRegion(a.line, a.column, b.line, b.column)
        ensureSelectionVisible()
        postInvalidate()
        return true
    }

    /**
     * Edit: Select All Occurrences - a caret on every occurrence of the selection, or of the word at the caret.
     *
     * THE SELECTION IS THE NEEDLE WHEN THERE IS ONE, so the command composes with Ctrl+D: pick one occurrence, then take them
     * all. With nothing selected the word under the caret is used, and a caret on whitespace says so rather than selecting the
     * whole document's empty string. The count comes back so the host can report it - and it is the count of CARETS, which is
     * what a reader counts on screen.
     */
    fun selectAllOccurrences(limit: Int = 500): Int {
        val c = cursor
        val str = text.toString()
        val needle = if (c.isSelected) str.substring(c.left, c.right)
        else MultiOps.wordAt(str, c.left)?.let { str.substring(it.first, it.second) }.orEmpty()
        if (needle.isEmpty()) {
            onCaretRefused?.invoke("Put the caret in a word, or select the text to match")
            return 0
        }
        val found = MultiOps.allOccurrences(str, needle, limit)
        if (found.isEmpty()) return 0
        guarded {
            val first = found[0]
            extras = found.drop(1)
            setPrimary(first)
            ensureSelectionVisible()
        }
        postInvalidate()
        return found.size
    }

    /** Ctrl+D: first press selects the word, later presses add the next occurrence as a new cursor. */    /** Ctrl+D: first press selects the word, later presses add the next occurrence as a new cursor. */
    /** Ctrl+D: first press selects the word, later presses add the next occurrence as a new cursor. */
    fun addNextOccurrence() {
        val c = cursor
        if (!c.isSelected) {
            selectWord(c.leftLine, c.leftColumn)
            return
        }
        val str = text.toString()
        val needle = str.substring(c.left, c.right)
        // Skip matches inside folded (hidden) lines: no caret may land in a hidden line.
        val fl = layout as? FoldingLayout
        val skipped = ArrayList<Sel>()
        var n: Sel? = null
        var tries = 0
        while (tries++ < 200) {
            val cand = MultiOps.nextOccurrence(str, all() + skipped, needle) ?: break
            if (fl != null && fl.isHidden(text.indexer.getCharPosition(cand.start).line)) { skipped.add(cand); continue }
            n = cand
            break
        }
        if (n == null) return
        guarded { extras = extras + primary(); setPrimary(n) }
        ensureSelectionVisible()
        postInvalidate()
    }

    private val foldPaint = Paint().apply { color = 0xFF3574F0.toInt(); style = Paint.Style.FILL }
    private val foldText = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt(); textAlign = Paint.Align.CENTER }

    /** Supplies foldable block ranges for gutter taps (set by MainActivity). */
    var foldableProvider: (() -> List<FoldRange>)? = null
    /** True for the left/only pane, false for the right pane of a split. Folds are kept per pane. */
    var primaryPane = true
    /** X inside the gutter slot between the line numbers and the divider; [k] 0..1 runs left to right. The slot is [dividerMarginLeft] wide. */
    private fun gutterX(k: Float) = measureTextRegionOffset() - dividerMarginRight - dividerWidth - dividerMarginLeft + dividerMarginLeft * k

    /** Git change bars live in the divider slot at k=0.72 (fold arrows own k=0.28). */
    private fun gitMarkX() = gutterX(0.72f)

    private fun reserveGutterSlot() { if (rowHeight > 0) setDividerMargin(rowHeight * 1.0f, dividerMarginRight) }

    override fun setTextSize(textSize: Float) { super.setTextSize(textSize); reserveGutterSlot(); syncStickyToViewport() }

    /**
     * Sticky scroll pins the enclosing block header as an extra row above the content, so it costs one
     * content row. In landscape with the IME up the viewport holds about five and a half rows and the pinned
     * header left only four whole content rows (frame side-right-land.png of run 47251911776; QA rule: at
     * least five whole content rows between the stack and the IME, caret row among them and whole, a partial
     * row clipped by the IME edge is normal). Turn it off while the viewport is short. Nine visible rows is
     * QA's cutoff: at eight a full three-row stack leaves five only when the first content row starts exactly
     * on the stack bottom, and one straddled row costs one of them; at nine a full stack leaves six, which
     * survives a straddle and still lands five whole. Called from the layout listener and from setTextSize,
     * because a font size change moves the row height (and so the row count) with the view size unchanged.
     */
    fun syncStickyToViewport() {
        val rowH = rowHeight
        val rows = if (rowH > 0) height / rowH else Int.MAX_VALUE
        val want = rows >= 9
        if (props.stickyScroll != want) { props.stickyScroll = want; postInvalidate() }
        // The QA row asserts this decision from the app's own numbers, so it states them when they change:
        // no Sora-internal call, and the row fails if the decision stops being taken rather than passing
        // on a missing log line.
        val msg = "sticky-rows editorH=$height rowH=$rowH rows=$rows sticky=$want"
        if (msg != lastStickyLog) { lastStickyLog = msg; android.util.Log.i("KeyPort", msg) }
    }

    /** Last sticky-rows line written, so the decision log fires on a change and not on every layout pass. */
    private var lastStickyLog = ""

    var breakpointProvider: (() -> Set<Int>)? = null
    /** The line the debugger is paused on, or null. Drawn as its own gutter mark, next to the breakpoint dots. */
    var pausedLineProvider: (() -> Int?)? = null
    /**
     * The occurrences of the identifier under the caret, as the language server reported them. Drawn as a background
     * wash behind the text so the user sees where else the name is used without leaving the line they are on. Set by
     * the activity from the LSP answer; empty means nothing to draw.
     */
    var highlightRanges: List<LspRange> = emptyList()
    private val bpPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFE5484D.toInt(); style = Paint.Style.FILL }
    private val pausedPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFE0A33E.toInt(); style = Paint.Style.FILL }
    private val hlPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x33E0A33E; style = Paint.Style.FILL }
    private val pausedPath = Path()

    /**
     * The paused line, as an arrow in the gutter. It is drawn where the breakpoint dots are so a debugger stop is
     * visible without reading the terminal - the terminal's own prompt is on a canvas and cannot be glanced at from
     * the code the way a mark beside the line can.
     */
    private fun drawPausedLine(canvas: Canvas) {
        val line = pausedLineProvider?.invoke() ?: return
        if (!isLineNumberEnabled || line < 0 || line >= text.lineCount) return
        val rh = rowHeight.toFloat()
        val fl = layout as? FoldingLayout
        val row = fl?.rowOfLine(line) ?: line
        val cy = row * rh + rh / 2f
        if (cy < offsetY - rh || cy > offsetY + height + rh) return
        val x = gutterX(0.22f)
        pausedPath.reset()
        pausedPath.moveTo(x - rh * 0.18f, cy - rh * 0.18f)
        pausedPath.lineTo(x + rh * 0.14f, cy)
        pausedPath.lineTo(x - rh * 0.18f, cy + rh * 0.18f)
        pausedPath.close()
        canvas.drawPath(pausedPath, pausedPaint)
    }

    /**
     * A wash behind every occurrence the server reported. The layout offset is in CONTENT coordinates (rowHeight *
     * (row + 1) for a row's bottom), which is why this is drawn beside the breakpoints and not inside the block that
     * undoes the scroll translation. Ranges are per line in practice; a range that spans lines is drawn line by line so
     * a long one cannot paint across the gutter.
     */
    private fun drawHighlights(canvas: Canvas) {
        if (highlightRanges.isEmpty() || text.lineCount == 0) return
        val rh = rowHeight.toFloat()
        for (r in highlightRanges) {
            val a = r.start.line; val b = r.end.line
            if (a < 0 || a >= text.lineCount) continue
            for (ln in a..minOf(b, text.lineCount - 1)) {
                val cols = text.getColumnCount(ln)
                val c0 = if (ln == a) minOf(r.start.character, cols) else 0
                val c1 = if (ln == b) minOf(r.end.character, cols) else cols
                if (c1 <= c0) continue
                val p0 = layout.getCharLayoutOffset(ln, c0)
                val p1 = layout.getCharLayoutOffset(ln, c1)
                val top = p0[0].toFloat() - rh
                val bottom = p0[0].toFloat()
                if (bottom < offsetY - rh || top > offsetY + height + rh) continue
                canvas.drawRect(p0[1].toFloat(), top, p1[1].toFloat(), bottom, hlPaint)
            }
        }
    }

    private fun drawBreakpoints(canvas: Canvas) {
        val bps = breakpointProvider?.invoke() ?: return
        if (bps.isEmpty() || !isLineNumberEnabled) return
        val rh = rowHeight.toFloat()
        val fl = layout as? FoldingLayout
        for (line in bps) {
            if (line >= text.lineCount) continue
            val row = fl?.rowOfLine(line) ?: line
            val cy = row * rh + rh / 2f
            if (cy < offsetY - rh || cy > offsetY + height + rh) continue
            canvas.drawCircle(gutterX(0.75f), cy, rh * 0.17f, bpPaint)
        }
    }

    /** Changed lines against git HEAD (see [LineDiff]); drawn as a bar at the left edge of the gutter. */
    @Volatile var gitMarks: List<GitHunk> = emptyList()
    /** Per-editor sequence for the debounced git-gutter refresh, so each split pane refreshes on its own. */
    val gitSeq = java.util.concurrent.atomic.AtomicInteger()
    /**
     * Debug builds only: the worst git-mark draw of the last 30 frames, logged once per 30 frames.
     * QA row GIT-WRAP-PERF-ABS reads these lines (tools/qa/split_rows.sh); a release build never logs.
     */
    private val perfLog = (ctx.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0

    companion object {
        /**
         * Sites whose drawing failure has already been reported. Process-wide on purpose: "once per session" is what the
         * reader wants, not once per editor instance, and it keeps the rule testable without constructing an editor.
         */
        private val drawFailureSites = java.util.HashSet<String>()

        /** True the first time a drawing site fails, false every time after it. Drawing runs on every repaint. */
        internal fun firstDrawFailure(site: String): Boolean = drawFailureSites.add(site)
    }
    private var dmMaxMs = 0L
    private var dmFrames = 0
    private val gmAdd = Paint().apply { color = 0xFF3FB950.toInt(); style = Paint.Style.FILL }
    private val gmChg = Paint().apply { color = 0xFF4C9BE8.toInt(); style = Paint.Style.FILL }
    private val gmDel = Paint().apply { color = 0xFFE5484D.toInt(); style = Paint.Style.FILL }

    /** Word wrap uses the stock layout: a line spans several rows, offsets are content coordinates (row bottom in [0]). */
    private fun wrapRowTop(line: Int): Float = layout.getCharLayoutOffset(line, 0)[0] - rowHeight
    private fun wrapRowBottom(line: Int): Float = layout.getCharLayoutOffset(line, text.getColumnCount(line))[0]

    private fun drawGitMarks(canvas: Canvas) {
        val marks = gitMarks
        if (marks.isEmpty() || !isLineNumberEnabled) return
        val rh = rowHeight.toFloat()
        val fl = layout as? FoldingLayout
        val w = resources.displayMetrics.density * 3f
        val visFirst = (firstVisibleLine - 1).coerceAtLeast(0)
        val visLast = lastVisibleLine + 1
        // The bar sits in the divider slot, right of the fold arrows: at x=0 it covered the first line-number digit.
        val x = gitMarkX()
        // View coordinates: rowOfLine * rh is a content y, subtract the scroll like getCharOffsetY does.
        for (h in marks) {
            if (h.newCount == 0) {
                val line = (h.newStart - 1).coerceIn(0, text.lineCount - 1)
                val y = (if (fl != null) fl.rowOfLine(line) * rh else wrapRowTop(line)) - drawOffY
                if (y + w / 2f < 0f || y - w / 2f > height) continue
                canvas.drawRect(x, maxOf(y - w / 2f, 0f), x + w * 3f, minOf(y + w / 2f, height.toFloat()), gmDel)
            } else {
                // Only visible lines: a 20k-line new file must not cost thousands of layout lookups per frame.
                val kFrom = (visFirst - (h.newStart - 1)).coerceAtLeast(0)
                val kTo = minOf(h.newCount - 1, visLast - (h.newStart - 1))
                if (fl == null && kTo >= kFrom) {
                    // Wrap mode: a hunk's lines are contiguous rows, so one rect from the top of the first
                    // visible line to the bottom of the last draws the same pixels as per-line rects with
                    // two layout queries total instead of two per line.
                    val firstLine = h.newStart - 1 + kFrom
                    val lastLine = minOf(h.newStart - 1 + kTo, text.lineCount - 1)
                    if (firstLine <= lastLine) {
                        val rawTop = wrapRowTop(firstLine) - drawOffY
                        val rawBottom = wrapRowBottom(lastLine) - drawOffY
                        if (rawBottom >= 0f && rawTop <= height) {
                            val top = maxOf(rawTop, 0f); val bottom = minOf(rawBottom, height.toFloat())
                            if (bottom > top) canvas.drawRect(x, top, x + w, bottom, if (h.oldCount == 0) gmAdd else gmChg)
                        }
                    }
                    continue
                }
                for (k in kFrom..kTo) {
                    val line = h.newStart - 1 + k
                    if (line >= text.lineCount) break
                    if (fl != null && fl.isHidden(line)) continue
                    val rawTop = (if (fl != null) fl.rowOfLine(line) * rh else wrapRowTop(line)) - drawOffY
                    val rawBottom = if (fl != null) rawTop + rh else wrapRowBottom(line) - drawOffY
                    if (rawBottom < 0 || rawTop > height) continue
                    // A wrapped line can straddle the top or bottom edge: clamp, the parent clip does not stop the bar bleeding into the tab strip.
                    val top = maxOf(rawTop, 0f); val bottom = minOf(rawBottom, height.toFloat())
                    if (bottom > top) canvas.drawRect(x, top, x + w, bottom, if (h.oldCount == 0) gmAdd else gmChg)
                }
            }
        }
    }

    private var foldableCache: List<FoldRange>? = null
    /** The keyboard or a bar changed the editor height: keep the caret line on screen (landscape with the keyboard leaves few rows). */
    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) {
        super.onSizeChanged(w, h, ow, oh)
        if (h < oh && hasFocus()) post { runCatching { ensureSelectionVisible() }; redrawSettled() }
        else if (h != oh) redrawSettled()
    }

    /**
     * After a resize or an automatic scroll the cached text rows can lag the scroll offset for a frame, while the fold arrows and chips
     * are drawn from the live offset (seen in landscape with the keyboard: overlays one row above the text). Redraw once things settle.
     */
    private fun redrawSettled() {
        postInvalidateOnAnimation()
        postDelayed({ invalidate() }, 80)
        postDelayed({ invalidate() }, 250)
    }

    private var foldableCacheDoc: Any? = null
    private fun foldable(): List<FoldRange> {
        if (foldableCacheDoc !== text) { foldableCache = null; foldableCacheDoc = text }
        return foldableCache ?: (foldableProvider?.invoke() ?: emptyList()).also { foldableCache = it }
    }
    private val arrowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF8A9099.toInt(); style = Paint.Style.FILL }
    private val arrowPath = android.graphics.Path()

    private fun drawFoldArrows(canvas: Canvas) {
        val fl = layout as? FoldingLayout
        if (fl == null) { drawFoldArrowsDisabled(canvas); return }
        if (!isLineNumberEnabled) return
        val rh = rowHeight.toFloat()
        val first = (drawOffY / rh).toInt().coerceAtLeast(0)
        val last = ((drawOffY + height) / rh).toInt() + 1
        val starts = HashSet<Int>()
        for (r in foldable()) starts.add(r.startLine)
        for (r in fl.ranges) starts.add(r.startLine)
        val s = rh * 0.16f
        for (row in first..last) {
            val line = try { fl.lineOfRow(row) } catch (_: Exception) { continue }
            if (line >= text.lineCount || line !in starts || fl.rowOfLine(line) != row) continue
            val cx = gutterX(0.28f)
            val cy = row * rh + rh / 2f - drawOffY
            arrowPath.reset()
            if (fl.isFoldedStart(line)) { arrowPath.moveTo(cx - s, cy - s * 1.4f); arrowPath.lineTo(cx - s, cy + s * 1.4f); arrowPath.lineTo(cx + s * 1.2f, cy) }
            else { arrowPath.moveTo(cx - s * 1.4f, cy - s); arrowPath.lineTo(cx + s * 1.4f, cy - s); arrowPath.lineTo(cx, cy + s * 1.2f) }
            arrowPath.close()
            canvas.drawPath(arrowPath, arrowPaint)
        }
    }

    /** Word wrap disables folding (a folded range cannot span wrapped rows): draw the foldable lines' arrows dimmed so the gutter does not look broken. */
    private val arrowPaintOff = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x338A9099; style = Paint.Style.FILL }
    private fun drawFoldArrowsDisabled(canvas: Canvas) {
        if (!isLineNumberEnabled) return
        val lay = layout ?: return
        val rh = rowHeight.toFloat()
        val starts = HashSet<Int>()
        for (r in foldable()) starts.add(r.startLine)
        if (starts.isEmpty()) return
        val s = rh * 0.16f
        val first = (drawOffY / rh).toInt().coerceAtLeast(0)
        val last = minOf(((drawOffY + height) / rh).toInt() + 1, lay.rowCount - 1)
        for (row in first..last) {
            val line = try { lay.getRowAt(row).lineIndex } catch (_: Exception) { continue }
            if (line !in starts) continue
            if (row > 0 && (try { lay.getRowAt(row - 1).lineIndex } catch (_: Exception) { -1 }) == line) continue
            val cx = gutterX(0.28f)
            val cy = row * rh + rh / 2f - drawOffY
            arrowPath.reset()
            arrowPath.moveTo(cx - s * 1.4f, cy - s); arrowPath.lineTo(cx + s * 1.4f, cy - s); arrowPath.lineTo(cx, cy + s * 1.2f)
            arrowPath.close()
            canvas.drawPath(arrowPath, arrowPaintOff)
        }
    }

    private var lastFoldLog = 0L
    private var drawOffY = 0
    private val chipRects = ArrayList<Pair<RectF, Int>>()
    private var tapLine = -1

    /** True when the tap lands on the first row of a foldable line while the dimmed (wrap-on) arrows are shown. */
    private fun hitDimmedFoldArrow(e: MotionEvent): Boolean {
        val lay = layout ?: return false
        val rh = rowHeight
        if (rh <= 0) return false
        val y = e.y + offsetY
        if (y < 0) return false
        val row = (y / rh).toInt()
        if (row >= lay.rowCount) return false
        val line = try { lay.getRowAt(row).lineIndex } catch (_: Exception) { return false }
        if (row > 0 && (try { lay.getRowAt(row - 1).lineIndex } catch (_: Exception) { -1 }) == line) return false
        return foldable().any { it.startLine == line }
    }

    private fun hitFold(e: MotionEvent): Int {
        val fl = layout as? FoldingLayout ?: return -1
        for ((r, line) in chipRects) if (r.contains(e.x, e.y)) return line
        if (isLineNumberEnabled && e.x < measureTextRegionOffset()) {
            val row = ((e.y + offsetY) / rowHeight).toInt()
            // Below the last line there is nothing to fold: do not map the tap onto the last line.
            if (e.y + offsetY < 0 || row > fl.rowOfLine((text.lineCount - 1).coerceAtLeast(0))) return -1
            val line = fl.lineOfRow(row)
            if (fl.isFoldedStart(line)) return line
            if (foldable().any { it.startLine == line }) return line
        }
        return -1
    }

    /**
     * While the terminal owns focus but the keyboard is still attached to this editor (the first characters after a tap on the terminal,
     * while the keyboard animates), text and keys are handed to the terminal instead of being typed here.
     */
    var redirectText: ((CharSequence) -> Boolean)? = null
    /** Clears the input connection's mirrored composing state when the caret moves outside our own edits, so the next word is never diffed against a stale composition. */
    var mcComposeReset: (() -> Unit)? = null
    var redirectKey: ((android.view.KeyEvent) -> Boolean)? = null

    /**
     * A ctrl chord a SOFT KEYBOARD delivered, offered to the host before it falls through.
     *
     * The InputConnection below handles DEL, ENTER, TAB and plain text, and hands anything carrying Ctrl to super - so a
     * chord typed on an on-screen keyboard never reaches dispatchKeyEvent, and if it lands in the editor at all, Sora's
     * own handler pastes because it ignores Shift. Ctrl+Shift+V is advertised as Markdown: Preview in the palette and the
     * keymap, so the host gets the chance to answer it here. Returning true means the chord was ours and is consumed;
     * false leaves every other ctrl chord exactly as it was.
     */
    var imeChord: ((android.view.KeyEvent) -> Boolean)? = null

    override fun onCreateInputConnection(attrs: android.view.inputmethod.EditorInfo): android.view.inputmethod.InputConnection? {
        val base = super.onCreateInputConnection(attrs) ?: return null
        return object : android.view.inputmethod.InputConnectionWrapper(base, true) {
            private var held = ""
            /** Composing text already typed at every caret while several carets are active (soft keyboard words arrive as composing text). */
            private var mcPrev = ""

            init {
                mcComposeReset = { mcPrev = "" }
            }

            /** Turns the keyboard's composing string [now] into edits at all carets: only the changed tail is retyped. */
            private fun mcCompose(now: String) {
                var common = 0
                val n = minOf(mcPrev.length, now.length)
                while (common < n && mcPrev[common] == now[common]) common++
                // Never split a surrogate pair: the code-point count below is what gets removed.
                while (common > 0 && ((common < mcPrev.length && Character.isLowSurrogate(mcPrev[common])) || (common < now.length && Character.isLowSurrogate(now[common])))) common--
                // THE TAIL IS COUNTED IN CODE POINTS, SO IT IS REMOVED IN CODE POINTS. backspace() now takes a whole
                // cluster, and this path knows exactly which characters changed: a cluster step here would delete the
                // letter under a haraka the keyboard had only just added.
                val drop = Character.codePointCount(mcPrev, common, mcPrev.length)
                if (drop > 0) applyReps { t, sels -> MultiOps.backspaceCodePoints(t, sels, drop) }
                if (now.length > common) { val add = now.substring(common); if (add == "\n") newline() else type(add) }
                mcPrev = now
            }

            override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean {
                if (text != null && redirectText?.invoke(text) == true) { held = ""; return true }
                // Extras can be dropped mid-composing (Esc, tap, selection change): the mirrored word is already
                // plain text, so keep diffing against it instead of letting the base insert the word a second time.
                if (text != null && (active || mcPrev.isNotEmpty())) { mcCompose(text.toString()); mcPrev = ""; return true }
                return super.commitText(text, newCursorPosition)
            }
            override fun setComposingText(text: CharSequence?, newCursorPosition: Int): Boolean {
                if (redirectText != null && redirectKey != null && text != null && redirectActive()) { held = text.toString(); return true }
                if (text != null && (active || mcPrev.isNotEmpty())) { mcCompose(text.toString()); return true }
                return super.setComposingText(text, newCursorPosition)
            }
            override fun finishComposingText(): Boolean {
                // The IME abandoned or restarted its composition (keyboard hidden/switched): never diff the next word against a stale mirror.
                mcPrev = ""
                if (held.isNotEmpty()) { val h = held; held = ""; if (redirectText?.invoke(h) == true) return true }
                if (active || mcPrev.isNotEmpty()) { mcPrev = ""; return true }
                return super.finishComposingText()
            }
            override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
                if (active) {
                    mcPrev = ""
                    // The lengths are UTF-16 units, so count the code points those units cover around the primary
                    // caret - and remove exactly those, not whole clusters: the IME asked for this many characters.
                    val str = text.toString()
                    val pos = cursor.left
                    val back = Character.codePointCount(str, (pos - beforeLength.coerceIn(0, 50)).coerceAtLeast(0), pos)
                    val fwd = Character.codePointCount(str, pos, (pos + afterLength.coerceIn(0, 50)).coerceAtMost(str.length))
                    if (back > 0) applyReps { t, sels -> MultiOps.backspaceCodePoints(t, sels, back) }
                    if (fwd > 0) applyReps { t, sels -> MultiOps.deleteForwardCodePoints(t, sels, fwd) }
                    return true
                }
                return super.deleteSurroundingText(beforeLength, afterLength)
            }
            override fun deleteSurroundingTextInCodePoints(beforeLength: Int, afterLength: Int): Boolean {
                if (active) {
                    mcPrev = ""
                    // this call's lengths ARE code points, so they are removed one code point at a time
                    val back = beforeLength.coerceIn(0, 50)
                    val fwd = afterLength.coerceIn(0, 50)
                    if (back > 0) applyReps { t, sels -> MultiOps.backspaceCodePoints(t, sels, back) }
                    if (fwd > 0) applyReps { t, sels -> MultiOps.deleteForwardCodePoints(t, sels, fwd) }
                    return true
                }
                return super.deleteSurroundingTextInCodePoints(beforeLength, afterLength)
            }
            override fun setComposingRegion(start: Int, end: Int): Boolean {
                if (active) {
                    // Autocorrect marks the just-typed word as composing: the word is already mirrored at every
                    // caret, so adopt it as the compose baseline; the next setComposingText/commitText diffs it.
                    mcPrev = try { text.subSequence(start, end).toString() } catch (_: Exception) { "" }
                    return true
                }
                return super.setComposingRegion(start, end)
            }
            override fun performEditorAction(actionCode: Int): Boolean {
                if (active) { mcPrev = "" }
                return super.performEditorAction(actionCode)
            }
            /** Soft keyboards stamp events with the stale Alt/Meta state of the last hardware chord (e.g. after Alt+Down adds a caret): for a virtual-keyboard event only Ctrl makes it a shortcut. */
            private fun imeTextModifiers(e: android.view.KeyEvent) = !e.isCtrlPressed &&
                (e.deviceId == android.view.KeyCharacterMap.VIRTUAL_KEYBOARD || (!e.isAltPressed && !e.isMetaPressed))
            override fun sendKeyEvent(event: android.view.KeyEvent): Boolean {
                if (redirectKey?.invoke(event) == true) return true
                // A CTRL CHORD FROM THE SOFT KEYBOARD IS THE HOST'S, not the view's: see imeChord. Down only, so the chord
                // is answered once and its release is not typed as a letter.
                //
                // NOT GATED ON `active`. Every other branch below is, because they edit text at every caret and there is
                // nothing to edit with one caret - but a chord is a command, not an edit, and the case it was written for
                // is the ordinary single-caret editor: a .md file open, the caret in it. Gated on `active` it was offered
                // only while several carets were on screen, which is the shape this file already carries a note about at
                // MainActivity's multiKey: a branch under a gate that is false in exactly the case it was written for.
                // It is offered here for every ctrl press on ACTION_DOWN, and the host answers false for everything that
                // is not its chord, so every other ctrl chord behaves exactly as before.
                if (event.action == android.view.KeyEvent.ACTION_DOWN && event.isCtrlPressed) {
                    val claimed = imeChord?.invoke(event) == true
                    // THE FIRST WITNESS ON THIS ROUTE, and it is written whether or not the chord was claimed. The
                    // hardware path always logs a keymap key= line, so a missing line there is NO-SIGNAL; on this route
                    // the wrapper is the only place a soft chord can be seen at all, and a line written only on success
                    // makes "the host refused it" and "the IME never sent an event" the same reading - with the user as
                    // the person pressing.
                    val chord = KeyBridge.input(event)?.toChord() ?: "code:${event.keyCode}"
                    android.util.Log.i("KeyPort", "keymap ime key=$chord claimed=$claimed")
                    if (claimed) return true
                }
                if (active && event.action == android.view.KeyEvent.ACTION_DOWN) {
                    when (event.keyCode) {
                        android.view.KeyEvent.KEYCODE_DEL -> { mcPrev = ""; backspace(); return true }
                        android.view.KeyEvent.KEYCODE_FORWARD_DEL -> { mcPrev = ""; deleteForward(); return true }
                        android.view.KeyEvent.KEYCODE_ENTER -> { mcPrev = ""; newline(); return true }
                    }
                }
                if (active && event.action == android.view.KeyEvent.ACTION_UP &&
                    (event.keyCode == android.view.KeyEvent.KEYCODE_DEL || event.keyCode == android.view.KeyEvent.KEYCODE_FORWARD_DEL || event.keyCode == android.view.KeyEvent.KEYCODE_ENTER)) return true
                // Soft keyboards deliver letters, digits, space and punctuation as plain key events too: type them at every caret.
                if (active && event.keyCode == android.view.KeyEvent.KEYCODE_TAB && imeTextModifiers(event)) {
                    // Like the hardware path: the indent unit (not a literal tab) at every caret; Shift+Tab or a selection falls through to indent/outdent.
                    if (!event.isShiftPressed && !anySelection()) {
                        if (event.action == android.view.KeyEvent.ACTION_DOWN) { mcPrev = ""; type(IndentStyle.unit) }
                        return true
                    }
                    return super.sendKeyEvent(event)
                }
                if (active && event.action == android.view.KeyEvent.ACTION_MULTIPLE && !event.characters.isNullOrEmpty()) { mcPrev = ""; type(event.characters); return true }
                if (active && imeTextModifiers(event)) {
                    val u = event.getUnicodeChar(event.metaState and android.view.KeyEvent.META_SHIFT_MASK)
                    if (u > 0 && (u and android.view.KeyCharacterMap.COMBINING_ACCENT) == 0) {
                        if (event.action == android.view.KeyEvent.ACTION_DOWN) { mcPrev = ""; type(String(Character.toChars(u))) }
                        return true
                    }
                }
                return super.sendKeyEvent(event)
            }
        }
    }

    /** Set by the host: true while the terminal owns focus. */
    var terminalOwnsFocus: () -> Boolean = { false }
    private fun redirectActive() = terminalOwnsFocus()

    /** Any touch: the host makes this pane the focus owner. */
    var onTouched: (() -> Unit)? = null

    /** A plain tap (finger up near where it went down, short press): the host makes sure the soft keyboard is showing. */
    var onTapped: (() -> Unit)? = null
    private var downX = 0f; private var downY = 0f; private var downT = 0L
    /** An Alt+Click gesture owns the touch stream from its down to its up/cancel, so Sora never moves the primary. */
    private var altClick = false
    private var altClickX = 0f
    private var altClickY = 0f
    private var altClickMoved = false

    override fun onKeyDown(keyCode: Int, event: android.view.KeyEvent): Boolean {
        if (keyCode == android.view.KeyEvent.KEYCODE_DPAD_DOWN || keyCode == android.view.KeyEvent.KEYCODE_DPAD_UP)
            android.util.Log.i("KeyPort", "ed-key code=$keyCode hasFocus=${hasFocus()} line=${cursor.leftLine}")
        return super.onKeyDown(keyCode, event)
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        // Any touch (including the fold gutter, which returns early below) makes this pane the focus owner.
        if (e.actionMasked == MotionEvent.ACTION_DOWN) { if (!hasFocus()) requestFocus(); onTouched?.invoke(); downX = e.x; downY = e.y; downT = e.eventTime; dropGoalX() }
        // ALT+CLICK BELONGS TO THE EXTRA CARETS. It is taken here, before Sora's gesture detector, because a normal tap
        // replaces the primary selection and the SelectionChangeEvent that follows drops every extra caret: the click
        // would then be handled with all the carets it was meant to extend already gone. The whole gesture is consumed
        // and only its up, within touch slop, toggles one hit-tested offset; dragging with Alt held does nothing.
        if (e.actionMasked == MotionEvent.ACTION_DOWN && (e.metaState and android.view.KeyEvent.META_ALT_ON) != 0 && e.pointerCount == 1) {
            altClick = true; altClickMoved = false; altClickX = e.x; altClickY = e.y
            return true
        }
        if (altClick) {
            val slop = android.view.ViewConfiguration.get(context).scaledTouchSlop
            when (e.actionMasked) {
                MotionEvent.ACTION_MOVE -> if (e.pointerCount != 1 || Math.abs(e.x - altClickX) > slop || Math.abs(e.y - altClickY) > slop) altClickMoved = true
                MotionEvent.ACTION_POINTER_DOWN, MotionEvent.ACTION_POINTER_UP -> altClickMoved = true
                MotionEvent.ACTION_UP -> {
                    altClick = false
                    if (!altClickMoved && e.pointerCount == 1 && Math.abs(e.x - altClickX) <= slop && Math.abs(e.y - altClickY) <= slop) {
                        offsetAt(e.x, e.y)?.let { toggleCaret(it) }
                    }
                }
                MotionEvent.ACTION_CANCEL -> altClick = false
            }
            return true
        }
        if (e.actionMasked == MotionEvent.ACTION_UP) {
            val slop = android.view.ViewConfiguration.get(context).scaledTouchSlop
            if (Math.abs(e.x - downX) <= slop && Math.abs(e.y - downY) <= slop && e.eventTime - downT < 500) onTapped?.invoke()
        }
        if (layout !is FoldingLayout && e.actionMasked == MotionEvent.ACTION_UP && isLineNumberEnabled) {
            // Treat it as a tap, not a scroll: the touch must start in the gutter and stay within slop/time, like onTapped.
            val tapSlop = android.view.ViewConfiguration.get(context).scaledTouchSlop
            if (downX < measureTextRegionOffset() && Math.abs(e.x - downX) <= tapSlop && Math.abs(e.y - downY) <= tapSlop && e.eventTime - downT < 500 && hitDimmedFoldArrow(e)) {
                android.widget.Toast.makeText(context, "Folding is off while word wrap is on", android.widget.Toast.LENGTH_SHORT).show()
            }
        }
        if (layout is FoldingLayout) {
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> { tapLine = hitFold(e); android.util.Log.i("KeyPort", "fold-gutter down x=${e.x.toInt()} y=${e.y.toInt()} hit=$tapLine"); if (tapLine >= 0) return true }
                MotionEvent.ACTION_UP -> if (tapLine >= 0) {
                    val line = tapLine; tapLine = -1
                    val upHit = hitFold(e)
                    android.util.Log.i("KeyPort", "fold-gutter up line=$line upHit=$upHit folded=${(layout as FoldingLayout).isFoldedStart(line)}")
                    if (upHit == line) {
                        val fl = layout as FoldingLayout
                        if (fl.isFoldedStart(line)) fl.unfoldAt(line)
                        else foldable().filter { it.startLine == line }.maxByOrNull { it.endLine }?.let {
                            if (fl.fold(it.startLine, it.endLine) && cursor.leftLine > it.startLine && cursor.leftLine <= it.endLine)
                                setSelection(it.startLine, text.getColumnCount(it.startLine), false)
                        }
                    }
                    return true
                }
                MotionEvent.ACTION_CANCEL -> if (tapLine >= 0) { tapLine = -1; return true }
                else -> if (tapLine >= 0) return true
            }
        }
        return super.onTouchEvent(e)
    }

    /** Draws a "... N lines" chip after each folded line. */
    private fun drawFoldMarkers(canvas: Canvas) {
        chipRects.clear()
        val fl = layout as? FoldingLayout ?: return
        val rs = fl.ranges
        if (rs.isEmpty()) return
        val rh = rowHeight.toFloat()
        chipRects.clear()
        foldText.textSize = rh * 0.55f
        if (System.currentTimeMillis() - lastFoldLog > 300) {
            lastFoldLog = System.currentTimeMillis()
            runCatching {
                val r0 = rs[0]
                val fm = android.graphics.Matrix(canvas.matrix)
                val fv = FloatArray(9); fm.getValues(fv)
                val row0 = fl.rowOfLine(r0.startLine)
                android.util.Log.w("KeyPort", "fold-draw preY=$drawOffY postY=$offsetY rh=$rh row0=$row0 rowTop0=${getRowTop(row0)} chY0=${getCharOffsetY(r0.startLine, 0)} ty=${fv[5]} scrY=${scrollY} h=$height w=$width startLine=${r0.startLine} lines=${text.lineCount}")
            }
        }
        for (r in rs) {
            try {
                if (r.startLine >= text.lineCount) continue
                val row = fl.rowOfLine(r.startLine)
                val top = getRowTop(row).toFloat() - drawOffY
                if (top + rh < 0 || top > height) continue
                val x = getCharOffsetX(r.startLine, text.getColumnCount(r.startLine)) + rh * 0.4f
                val label = "... ${r.endLine - r.startLine}"
                val w = foldText.measureText(label) + rh * 0.6f
                chipRects.add(Pair(RectF(x, top, x + w, top + rh), r.startLine))
                canvas.drawRoundRect(x, top + rh * 0.15f, x + w, top + rh * 0.85f, rh * 0.2f, rh * 0.2f, foldPaint)
                canvas.drawText(label, x + w / 2f, top + rh * 0.62f, foldText)
            } catch (t: Exception) { noteDrawFailure("fold chip", t) }
        }
    }

    /** Jumps, searches and goto-line open the fold that hides their target. */
    override fun setSelection(line: Int, column: Int, makeItVisible: Boolean, cause: Int) {
        if (makeItVisible) (layout as? FoldingLayout)?.reveal(line)
        super.setSelection(line, column, makeItVisible, cause)
    }

    override fun setSelectionRegion(lineLeft: Int, columnLeft: Int, lineRight: Int, columnRight: Int, makeRightVisible: Boolean, cause: Int) {
        if (makeRightVisible) (layout as? FoldingLayout)?.reveal(lineLeft)
        super.setSelectionRegion(lineLeft, columnLeft, lineRight, columnRight, makeRightVisible, cause)
    }

    override fun onDraw(canvas: Canvas) {
        val preY = offsetY
        super.onDraw(canvas)
        drawOffY = preY
        // The framework translates the canvas by -scroll before onDraw (Sora cancels it inside its own draw), so the
        // overlays below are laid out in view coordinates: undo the scroll translation for them.
        val ovCount = canvas.save()
        canvas.translate(scrollX.toFloat(), scrollY.toFloat())
        // A row half above the top edge drew its fold arrow, chip and carets over the menu bar (landscape with the keyboard up).
        canvas.clipRect(0f, 0f, width.toFloat(), height.toFloat())
        try {
            drawFoldMarkers(canvas)
            drawFoldArrows(canvas)
            val pt0 = if (perfLog) System.nanoTime() else 0L
            drawGitMarks(canvas)
            if (perfLog) perfDrawMarks(pt0)
            drawExtras(canvas)   // extra carets and selections are view coordinates too
        } finally { canvas.restoreToCount(ovCount) }
        drawBreakpoints(canvas)   // laid out in content coordinates (the scroll translation is still applied)
        drawPausedLine(canvas)
        drawHighlights(canvas)    // same coordinates: the layout offset is content, the scroll is still applied
    }

    /** Emits `perf: drawmarks lines=<n> ms=<worst of the window>` so a QA row can read the cost instead of judging a video. */
    private fun perfDrawMarks(t0: Long) {
        val ms = (System.nanoTime() - t0) / 1_000_000
        if (ms > dmMaxMs) dmMaxMs = ms
        if (++dmFrames >= 30) {
            android.util.Log.d("KpPerf", "perf: drawmarks lines=${text.lineCount} ms=$dmMaxMs frames=$dmFrames")
            dmMaxMs = 0; dmFrames = 0
        }
    }

    /**
     * True the first time a drawing site fails, false every time after it. Drawing runs on every repaint, so a permanent
     * failure on one line would otherwise write a line per frame; the caller logs only when this says yes. Pure and
     * internal so the rule itself can be tested on the JVM without an Android log.
     */

    /** A drawing failure that is swallowed anyway, said once: which site, and what threw, without a stack trace. */
    private fun noteDrawFailure(site: String, t: Throwable) {
        if (!firstDrawFailure(site)) return
        android.util.Log.w("KeyPort", "draw: $site failed and was swallowed (" + t.javaClass.simpleName + ": " + t.message + ") - this site will not be logged again this session")
    }

    /** The last continuation-bar direction logged, so the line is written when the side changes, not on every frame. */
    @Volatile private var lastContSide: String? = null

    private fun drawExtras(canvas: Canvas) {
        if (extras.isEmpty()) return
        val rh = rowHeight.toFloat()
        val content = text
        for (s in extras) {
            try {
                if (!s.empty) {
                    val a = content.indexer.getCharPosition(s.start)
                    val b = content.indexer.getCharPosition(s.end)
                    for (ln in a.line..b.line) {
                        if (ln >= content.lineCount) break
                        val lineLen = content.getColumnCount(ln)
                        val c0 = if (ln == a.line) a.column else 0
                        val c1 = if (ln == b.line) b.column else lineLen
                        val yEnd = getCharOffsetY(ln, c1)
                        if (yEnd < 0f || getCharOffsetY(ln, c0) - rh > height) continue
                        // Same bidi-aware ranges the editor itself uses for the primary selection: per layout row,
                        // TextRow.iterateBackgroundRegions gives the exact x span of the selected glyphs. Per-char
                        // getCharOffsetX returns the same x for every char of an RTL cluster, which collapses a SPAN.
                        // THAT IS ABOUT THE SPAN AND NOT ABOUT THE CARET: the bar below is drawn with getCharOffsetX on
                        // purpose, because that is the function sora's own insert caret uses (EditorRenderer draws its
                        // centerX from layout.getCharLayoutOffset(line, column)[1] with the same three terms), and the
                        // right-to-left flag sora passes its caret changes the handle and the bidi indicator, not the x.
                        // All coordinates are view coordinates (getRowTop/getCharOffset* already subtract the scroll).
                        val lay = layout
                        val reg = measureTextRegionOffset().toFloat() - offsetX
                        val mini = if (isWordwrap && (nonPrintablePaintingFlags and io.github.rosemoe.sora.widget.CodeEditor.FLAG_DRAW_SOFT_WRAP) != 0) renderer.miniGraphWidth else 0f
                        val r0 = firstVisibleRow.coerceAtLeast(0)
                        val r1 = lastVisibleRow.coerceAtMost(lay.rowCount - 1)
                        for (r in r0..r1) {
                            val row = lay.getRowAt(r)
                            if (row.lineIndex != ln) continue
                            val sc = maxOf(c0, row.startColumn)
                            val ec = minOf(c1, row.endColumn)
                            if (sc >= ec) continue
                            val top = getRowTop(r).toFloat() - offsetY
                            if (top + rh < 0 || top > height) continue
                            val fx = reg + row.renderTranslateX + (if (!row.isLeadingRow) mini else 0f)
                            try {
                                renderer.createTextRow(r).iterateBackgroundRegions(sc, ec, false, false) { xl, xr ->
                                    canvas.drawRect(fx + xl, top, fx + xr, top + rh, selPaint)
                                    true
                                }
                            } catch (t: Exception) { noteDrawFailure("extra selection", t) }
                        }
                        val y = yEnd
                        // THE CONTINUATION BAR SITS ON THE SIDE THE LINE ENDS ON. On an RTL line the characters run from
                        // the right margin leftwards, so getCharOffsetX at the line length is the LEFT edge and a bar drawn
                        // to its right lands in the middle of the text instead of past it.
                        if (ln != b.line) {
                            val xe = getCharOffsetX(ln, lineLen)
                            val rtl = lineLen > 0 && content.isRtlAt(ln, lineLen - 1)
                            // THE SIDE IS A DECISION, AND A ROW CAN ONLY SEE IT IF IT IS SAID. The bar is drawn on the
                            // canvas, so the only machine signal for MULTI-RTL-CONTINUATION is this line: it names the
                            // direction the bar was drawn for, on the line it was drawn on. Written when the decision
                            // changes rather than per frame, because drawing runs on every repaint.
                            val side = if (rtl) "rtl" else "ltr"
                            if (side != lastContSide) {
                                lastContSide = side
                                android.util.Log.i("KeyPort", "rtl-cont side=" + side + " line=" + ln + " len=" + lineLen)
                            }
                            val fx0 = CaretGeometry.continuationFillX(rtl, xe, rh * 0.4f)
                            canvas.drawRect(fx0, y - rh, fx0 + rh * 0.4f, y, selPaint)
                        }
                    }
                }
                val h = content.indexer.getCharPosition(s.head)
                val x = getCharOffsetX(h.line, h.column)
                val y = getCharOffsetY(h.line, h.column)
                canvas.drawRect(x, y - rh, x + 3f, y, caretPaint)
            } catch (t: Exception) { noteDrawFailure("extra caret", t) }
        }
    }
}
