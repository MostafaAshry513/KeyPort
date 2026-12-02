package app.keyport.ide

import android.view.KeyEvent
import org.junit.Assert.*
import org.junit.Test

class DebugKeysTest {
    @Test fun pdbMapping() {
        assertEquals("n", DebugKeys.pdbCommand(KeyEvent.KEYCODE_F10, false))
        assertEquals("n", DebugKeys.pdbCommand(KeyEvent.KEYCODE_F10, true))   // Shift+F10 is not a pdb key, keep next
        assertEquals("s", DebugKeys.pdbCommand(KeyEvent.KEYCODE_F11, false))
        assertEquals("r", DebugKeys.pdbCommand(KeyEvent.KEYCODE_F11, true))
        assertEquals("c", DebugKeys.pdbCommand(KeyEvent.KEYCODE_F6, false))
        assertEquals("q", DebugKeys.pdbCommand(KeyEvent.KEYCODE_F6, true))
        assertNull(DebugKeys.pdbCommand(KeyEvent.KEYCODE_F7, false))
        assertNull(DebugKeys.pdbCommand(KeyEvent.KEYCODE_F5, false))
    }
}
