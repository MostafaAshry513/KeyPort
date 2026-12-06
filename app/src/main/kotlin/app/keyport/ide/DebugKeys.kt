package app.keyport.ide

import android.view.KeyEvent

/** pdb keys while a debug terminal is attached: F10 next, F11 step, Shift+F11 return, F6 continue, Shift+F6 quit. */
object DebugKeys {
    /** True when the last non-blank row of [lines] is a pdb prompt, so debug keys must not leak into a normal shell. */
    fun atPdbPrompt(lines: List<String>): Boolean =
        lines.lastOrNull { it.isNotBlank() }?.trimStart()?.startsWith("(Pdb)") == true

    fun pdbCommand(keyCode: Int, shift: Boolean): String? = null   // control build: the pdb key route is off
}
