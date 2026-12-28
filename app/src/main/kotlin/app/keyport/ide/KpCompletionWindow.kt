package app.keyport.ide

import android.view.KeyEvent
import io.github.rosemoe.sora.event.EditorKeyEvent
import io.github.rosemoe.sora.event.Unsubscribe
import io.github.rosemoe.sora.widget.CodeEditor
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion

/**
 * Completion window that never lets a stale list eat Enter or Tab: when the window is showing and the
 * item the key would commit does not match the typed word prefix (prefix match, or subsequence for two
 * or more characters, mirroring the publish filter), the window is dismissed instead and the key falls
 * through to the editor, so Enter stays a plain newline. A stale popup (e.g. the previous list still
 * showing while a slow jedi request is in flight) must never rewrite a line or swallow the key.
 */
class KpCompletionWindow(editor: CodeEditor) : EditorAutoCompletion(editor) {

    init {
        // The activity survives rotation (configChanges), so this window would otherwise stay up at
        // stale coordinates and can cover the IME keys (QA rotate-popup-land, run 47189600960).
        // Dismiss on any editor size change (rotation, IME toggle); the next keystroke re-triggers.
        editor.addOnLayoutChangeListener { _, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom ->
            if (right - left != oldRight - oldLeft || bottom - top != oldBottom - oldTop) hide("layout-change")
        }
        // THE VERTICAL FACTS A ROW CANNOT GET ANY OTHER WAY. The editor knows where the caret row is in its own
        // coordinates and the app knows where the keyboard starts (PopupFacts, written from the insets listener), so the
        // placement line reports caretTop, caretBottom, editorTop and imeTop together. Additive: it only adds words to a
        // line that was already being written, and nothing here changes what the popup does.
        setGeometry(object : EditorAutoCompletion.Geometry {
            override fun extra(): String {
                val loc = IntArray(2)
                editor.getLocationOnScreen(loc)
                // THE LAYOUT CAN BE NULL, AND THE FACTS ARE OPTIONAL. CodeEditor.setLayoutFactory nulls the layout
                // before rebuilding it, so a placement asked for in that window threw NullPointerException at the
                // getCharLayoutOffset call below (report 2026-12-26-584e5f3). These are words appended to a diagnostic
                // line; the editor must not go down for them, so the line falls back to the two facts that need no
                // layout. THE CALLER'S GUARD IS THE ONE THAT HOLDS THIS TODAY: updateCompletionWindowPosition returns
                // before it publishes, so this line is not reached while that guard stands. It is kept as a second
                // belt for a caller that asks the geometry directly, and CompletionNoLayoutTest holds the caller's
                // half, not this one - a comment claiming a test it does not have is how a guard stops being real.
                val layout = editor.layout
                    ?: return "editorTop=${loc[1]} imeTop=${PopupFacts.imeTopPx}"
                val cp = editor.cursor.left()
                val off = runCatching { layout.getCharLayoutOffset(cp.line, cp.column) }.getOrNull()
                    ?: return "editorTop=${loc[1]} imeTop=${PopupFacts.imeTopPx}"
                // SCREEN PX, AND THE SCROLL IS SUBTRACTED. getCharLayoutOffset returns CONTENT coordinates - the caret row's
                // bottom as rowHeight * (row + 1), with no scroll - so a scrolled editor would report a caret row that is
                // not the one on screen, and a row comparing the popup against it would be comparing two frames. Content
                // to view is minus offsetY; view to screen is plus the editor's own screen y.
                val rowBottom = off[0].toInt()
                val caretTop = loc[1] + rowBottom - editor.offsetY - editor.rowHeight
                return "caretTop=$caretTop caretBottom=${caretTop + editor.rowHeight}" +
                    " editorTop=${loc[1]} imeTop=${PopupFacts.imeTopPx}"
            }
        })
    }

    /**
     * AN ANSWER OF NOTHING CLOSES THE LIST; IT DOES NOT LEAVE THE LAST ONE UP.
     *
     * sora's CompletionThread.run() shows the list only when publisher.hasData(), and when a request produces nothing it
     * does nothing at all - the adapter still holds the previous request's items and the window is still on screen. The
     * shape measured on 2026-12-28 (ACCEPT-PY-MEMBER-DOT): typing "A" puts 11 globals up, the "." that follows
     * publishes 0 items, and the reader is left looking at class A and class ArithmeticError after a dot - a list that
     * belongs to the character before the one just typed. Showing nothing is the honest answer to "what are A's
     * members"; showing the previous answer is worse than showing nothing, because it looks like an answer.
     *
     * setLoading(false) is where sora's thread has finished with the publisher, so hasData() is final there. The
     * isCompletionInProgress() guard keeps a superseded request from closing a list a newer one is about to fill, and
     * the line is written before the hide so a row can read that the list closed BECAUSE the answer was empty rather
     * than because a key or a scroll moved it.
     */
    override fun setLoading(loading: Boolean) {
        super.setLoading(loading)
        if (loading || isCompletionInProgress() || !isShowing) return
        val had = runCatching { publisher?.hasData() ?: true }.getOrDefault(true)
        if (had) return
        android.util.Log.i("KeyPort", "popup-empty showing=true items=0 - the request answered nothing, so the previous list is dismissed")
        hide("empty")
    }

    /**
     * THE LAST REASON THE WINDOW WENT AWAY. hide(reason) logs every dismissal, but nothing carried the reason forward to
     * the next key, so a commit-key line could say showing=false and leave a reader to guess whether the popup was
     * never up, was dismissed by a focus change, or was replaced by an empty later request. The commit-key line prints
     * this beside the count so one line answers both.
     */
    @Volatile private var lastHideReason: String = "-"
    // WHEN IT HAPPENED, AND WHETHER ANYTHING WAS ON SCREEN. A reason carried forward with no age reads as this key's own
    // work: the device line said `hide=unspecified` at a Tab press whose popup was not up, and the nearest hide with that
    // reason was 1.35 seconds earlier - two popup-hide-notshowing lines, not this key. The age and the wasShowing flag
    // are what let a reader tell "this key hid the list" from "the last hide was a while ago and this key had nothing to
    // hide"; the count matches the popup-hide line it belongs to, so the two can be read together.
    @Volatile private var lastHideAtMs: Long = 0L
    @Volatile private var lastHideWasShowing: Boolean = false
    @Volatile private var lastHideN: Int = 0

    override fun hide(reason: String) {
        val was = isShowing
        lastHideReason = reason
        lastHideAtMs = System.currentTimeMillis()
        lastHideWasShowing = was
        if (was) lastHideN++
        super.hide(reason)
    }

    override fun onKeyEvent(event: EditorKeyEvent, unsubscribe: Unsubscribe) {
        // THE KEY DECISION, WRITTEN DOWN. Sora's commit branch (EditorAutoCompletion.onKeyEvent:245) takes a key only
        // when isShowing() and then commits only when currentSelection != -1, and neither fact survives the keystroke:
        // a newline through that branch can mean the window was not up, or was up with an adapter holding nothing, or
        // held items with no row selected, and nothing in an artifact says which. Every argument about it tonight has
        // been read off a screenshot. This prints on the three keys that branch owns and it prints the components
        // separately rather than one boolean, because isShowing is the sum of three different facts here: the real
        // PopupWindow (super.isShowing, which is what the branch tests), a pending show request, and a request thread
        // still running. A single showing=true would reproduce the ambiguity this exists to remove.
        if (event.eventType == EditorKeyEvent.Type.DOWN &&
            (event.keyCode == KeyEvent.KEYCODE_ENTER || event.keyCode == KeyEvent.KEYCODE_TAB ||
                event.keyCode == KeyEvent.KEYCODE_DPAD_DOWN)
        ) {
            val count = runCatching { layout.getCompletionList().getAdapter()?.getCount() ?: -1 }.getOrDefault(-1)
            val hideAgo = if (lastHideAtMs == 0L) -1L else System.currentTimeMillis() - lastHideAtMs
            android.util.Log.i("KeyPort", "commit-key k=${event.keyCode} showing=$isShowing inProgress=$isCompletionInProgress sel=$currentSelection thread=${completionThread != null} count=$count hide=$lastHideReason hideAgoMs=$hideAgo hideShowing=$lastHideWasShowing hideN=$lastHideN")
        }
        // Sora's default Esc only clears the selection and never dismisses this window, so Esc-then-Enter
        // committed the selected item. Ide behaviour: Esc closes the popup and nothing else.
        if (event.eventType == EditorKeyEvent.Type.DOWN && isShowing &&
            event.keyCode == KeyEvent.KEYCODE_ESCAPE && !event.isCtrlPressed && !event.isAltPressed && !event.isShiftPressed
        ) {
            hide("esc")
            event.markAsConsumed()
            return
        }
        if (event.eventType == EditorKeyEvent.Type.DOWN && isShowing &&
            (event.keyCode == KeyEvent.KEYCODE_ENTER || event.keyCode == KeyEvent.KEYCODE_TAB) &&
            !event.isCtrlPressed && !event.isAltPressed && !event.isShiftPressed
        ) {
            // Sora commits the current selection, or the first row when none is selected yet
            // (Tab always, and Enter with selectCompletionItemOnEnterForSoftKbd).
            val pos = if (currentSelection == -1) 0 else currentSelection
            // A GC'd list (null here) falls through to sora's normal commit - the old behaviour.
            val item = lastAttachedItems?.get()?.getOrNull(pos)
            if (item != null && !matchesTypedPrefix(item.label.toString())) {
                hide("enter-mismatch")
                return // not consumed: the key reaches the editor as a plain newline/indent
            }
        }
        super.onKeyEvent(event, unsubscribe)
    }

    /** Identifier characters right before the cursor on its line. */
    private fun typedPrefix(): String {
        val cp = editor.cursor.left()
        val line = editor.text.getLine(cp.line).toString()
        val end = cp.column.coerceAtMost(line.length)
        var s = end
        // Same word characters as the completion providers (CompletionHelper.computePrefix), so a
        // typed "$a" legitimately matches the "$a" label instead of being treated as an empty prefix.
        while (s > 0 && Character.isJavaIdentifierPart(line[s - 1])) s--
        return line.substring(s, end)
    }

    private fun matchesTypedPrefix(label: String): Boolean {
        val p = typedPrefix()
        if (p.isEmpty() || label.startsWith(p, ignoreCase = true)) return true
        if (p.length < 2) return false
        var k = 0
        for (ch in label) if (k < p.length && ch.lowercaseChar() == p[k].lowercaseChar()) k++
        return k == p.length
    }
}

/**
 * The keyboard's top edge in SCREEN pixels, -1 while it is down: the one vertical fact the app has and the editor does
 * not. Screen, not window: it is reported on the same line as editorTop and caretTop, which come from
 * getLocationOnScreen, and two frames on one line is how a row ends up subtracting a window value from a screen one.
 */
object PopupFacts {
    @Volatile
    var imeTopPx: Int = -1
}
