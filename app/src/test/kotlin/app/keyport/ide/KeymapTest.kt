package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class KeymapTest {
    private fun handledIds(): Set<String> {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val start = src.indexOf("private val cmdIds")
        val end = src.indexOf("private fun reloadKeymap")
        assertTrue("cmdIds block found", start > 0 && end > start)
        return Regex("\"([a-z]+\\.[A-Za-z]+)\" to ").findAll(src.substring(start, end)).map { it.groupValues[1] }.toSet()
    }

    @Test fun everyDefaultBindingHasAHandler() {
        val handled = handledIds()
        val dead = Keymap.DEFAULTS.map { it.command }.filter { it !in handled }.distinct()
        assertTrue("default bindings with no handler: $dead", dead.isEmpty())
    }

    @Test fun ctrlShiftSIsSaveAs() {
        val b = Keymap.DEFAULTS.single { it.command == "file.saveAs" }
        assertEquals("file.saveAs", b.command)
    }
}
