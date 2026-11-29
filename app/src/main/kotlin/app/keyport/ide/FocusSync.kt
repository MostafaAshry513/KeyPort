package app.keyport.ide

import android.view.View

/**
 * Binds app-level pane focus to real Android view focus, so a touch on a pane moves input to it.
 * [terminalOwns] / [editorOrTerminalMode] read the app state; [set] writes it (true = terminal).
 * Only switches between editor and terminal; any other mode (palette, find, tree) is left alone.
 */
object FocusSync {
    fun install(root: View, editorOrTerminalMode: () -> Boolean, set: (terminal: Boolean) -> Unit) {
        root.viewTreeObserver.addOnGlobalFocusChangeListener { _, nv ->
            if (!editorOrTerminalMode()) return@addOnGlobalFocusChangeListener
            when (nv) {
                is TerminalPane -> set(true)
                is KpEditor -> set(false)
            }
        }
    }
}
