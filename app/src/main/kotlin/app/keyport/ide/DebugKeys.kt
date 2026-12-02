package app.keyport.ide

import android.view.KeyEvent

/** pdb keys while a debug terminal is attached: F10 next, F11 step, Shift+F11 return, F6 continue, Shift+F6 quit. */
object DebugKeys {
    fun pdbCommand(keyCode: Int, shift: Boolean): String? = when (keyCode) {
        KeyEvent.KEYCODE_F10 -> "n"
        KeyEvent.KEYCODE_F11 -> if (shift) "r" else "s"
        KeyEvent.KEYCODE_F6 -> if (shift) "q" else "c"
        else -> null
    }
}
