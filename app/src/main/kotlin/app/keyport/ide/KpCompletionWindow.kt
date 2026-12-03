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
            if (right - left != oldRight - oldLeft || bottom - top != oldBottom - oldTop) hide()
        }
    }

    override fun onKeyEvent(event: EditorKeyEvent, unsubscribe: Unsubscribe) {
        // Sora's default Esc only clears the selection and never dismisses this window, so Esc-then-Enter
        // committed the selected item. Ide behaviour: Esc closes the popup and nothing else.
        if (event.eventType == EditorKeyEvent.Type.DOWN && isShowing &&
            event.keyCode == KeyEvent.KEYCODE_ESCAPE && !event.isCtrlPressed && !event.isAltPressed && !event.isShiftPressed
        ) {
            hide()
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
                hide()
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
