package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SETTINGS: COPY THE KEYBINDINGS AS TEXT - one `chord  command` per line, sorted by chord, with a binding's context in
 * brackets and a removal written as it is.
 */
class KeymapTextTest {
    private fun binding(chord: String, command: String, ctx: String? = null): Binding =
        Binding(KeySeq.parse(chord)!!, command, ctx)

    @Test fun theTableIsSortedByChordAndNamesEachCommand() {
        val text = KeymapText.format(listOf(binding("ctrl+s", "file.save"), binding("ctrl+a", "edit.selectAll")))
        assertEquals("ctrl+a  edit.selectAll\nctrl+s  file.save", text)
    }

    @Test fun aContextIsShownInBracketsAndARemovalIsShownAsItIs() {
        val text = KeymapText.format(listOf(binding("ctrl+k", "edit.deleteLine", "editor"), binding("ctrl+j", "-edit.deleteLine")))
        assertEquals("ctrl+j  -edit.deleteLine\nctrl+k  edit.deleteLine [editor]", text)
    }

    @Test fun theRealDefaultsFormatIntoOneLinePerBinding() {
        val text = KeymapText.format(Keymap.DEFAULTS)
        assertEquals(Keymap.DEFAULTS.size, text.split("\n").size)
        assertTrue("a known default is there", text.contains("ctrl+s  file.save"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Settings: Copy the Keybindings as Text\", \"\") { copyKeymapText() }"))
        assertTrue(act.contains("\"settings.copyKeys\" to { copyKeymapText() }"))
        val helper = Regex("private fun copyKeymapText\\(\\) \\{([\\s\\S]{0,400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("KeymapText.format(keymap.bindings)"))
        assertTrue(helper.contains("setClipboard(text)"))
    }
}
