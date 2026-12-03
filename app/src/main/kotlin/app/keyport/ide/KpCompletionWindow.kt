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

    override fun onKeyEvent(event: EditorKeyEvent, unsubscribe: Unsubscribe) {
        if (event.eventType == EditorKeyEvent.Type.DOWN && isShowing &&
            (event.keyCode == KeyEvent.KEYCODE_ENTER || event.keyCode == KeyEvent.KEYCODE_TAB) &&
            !event.isCtrlPressed && !event.isAltPressed && !event.isShiftPressed
        ) {
            // Sora commits the current selection, or the first row when none is selected yet
            // (Tab always, and Enter with selectCompletionItemOnEnterForSoftKbd).
            val pos = if (currentSelection == -1) 0 else currentSelection
            val item = lastAttachedItems?.get()?.getOrNull(pos)
            if (item != null && !matchesTypedPrefix(item.label)) {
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
        while (s > 0 && (line[s - 1].isLetterOrDigit() || line[s - 1] == '_')) s--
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
