package app.keyport.ide

import android.content.Context
import android.text.InputType
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection

/**
 * Invisible text target for the hand-drawn palette, find bar and go-to bar. It owns Android focus while one of them is
 * open, so the soft keyboard (and IME languages such as Arabic) types into it. Hardware keys never reach it: the activity
 * routes those before any view.
 */
class ImeBridge(ctx: Context) : View(ctx) {
    var onText: (String) -> Unit = {}
    var onDelete: () -> Unit = {}
    var onEnter: () -> Unit = {}
    /** Go-to-line: show a number pad. */
    var numeric = false

    init { isFocusable = true; isFocusableInTouchMode = true }

    override fun onCheckIsTextEditor(): Boolean = true

    override fun onCreateInputConnection(attrs: EditorInfo): InputConnection {
        attrs.inputType = if (numeric) InputType.TYPE_CLASS_NUMBER
        else InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
        attrs.imeOptions = EditorInfo.IME_FLAG_NO_FULLSCREEN or EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_ACTION_DONE
        return object : BaseInputConnection(this, false) {
            private var composing = ""
            private fun deliver(t: String) {
                val sb = StringBuilder()
                for (ch in t) {
                    if (ch == '\n' || ch == '\r') { if (sb.isNotEmpty()) { onText(sb.toString()); sb.setLength(0) }; onEnter() }
                    else sb.append(ch)
                }
                if (sb.isNotEmpty()) onText(sb.toString())
            }
            override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean { composing = ""; if (text != null) deliver(text.toString()); return true }
            override fun setComposingText(text: CharSequence?, newCursorPosition: Int): Boolean { composing = text?.toString() ?: ""; return true }
            override fun finishComposingText(): Boolean { if (composing.isNotEmpty()) deliver(composing); composing = ""; return true }
            override fun deleteSurroundingText(before: Int, after: Int): Boolean { repeat(maxOf(before, 1)) { onDelete() }; return true }
            override fun performEditorAction(actionCode: Int): Boolean { onEnter(); return true }
            override fun sendKeyEvent(event: KeyEvent): Boolean {
                if (event.action == KeyEvent.ACTION_DOWN) when (event.keyCode) {
                    KeyEvent.KEYCODE_DEL -> onDelete()
                    KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> onEnter()
                }
                return true
            }
        }
    }
}

/** What a go-to-line field accepts from the IME: digits, and the one colon a `Ln:Col` position carries. */
fun gotoDigits(s: String): String = GotoInput.filter(s)
