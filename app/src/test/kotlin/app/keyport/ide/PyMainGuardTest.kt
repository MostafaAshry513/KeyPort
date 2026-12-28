package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PYTHON: INSERT MAIN GUARD - append the `if __name__ == "__main__":` block with one blank line above it, leaving the
 * existing text byte-for-byte, and refuse a file that already has a guard. The command also refuses non-Python and
 * read-only tabs and replaces the content in one edit (wiring read from the source).
 */
class PyMainGuardTest {
    @Test fun anEmptyFileGetsTheGuardAlone() {
        assertEquals(PyMainGuard.BLOCK, PyMainGuard.insert(""))
    }

    @Test fun existingTextKeepsItsBytesAndGetsOneBlankLineAboveTheGuard() {
        assertEquals("print(1)\n\n" + PyMainGuard.BLOCK, PyMainGuard.insert("print(1)"))
        assertEquals("print(1)\n\n" + PyMainGuard.BLOCK, PyMainGuard.insert("print(1)\n"))
        assertEquals("print(1)\n\n" + PyMainGuard.BLOCK, PyMainGuard.insert("print(1)\n\n"))
        assertEquals("  x = 1".plus("\n\n") + PyMainGuard.BLOCK, PyMainGuard.insert("  x = 1"))
    }

    @Test fun anExistingGuardInAnyQuoteStyleOrSpacingIsRefused() {
        assertNull(PyMainGuard.insert("if __name__ == \"__main__\":\n    main()\n"))
        assertNull(PyMainGuard.insert("if __name__ == '__main__':\n    main()\n"))
        assertNull(PyMainGuard.insert("x = 1\n\nif   __name__=='__main__' :\n    main()\n"))
    }

    @Test fun thePaletteRowAndHandlerAreWired() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Python: Insert Main Guard\", \"\") { insertMainGuard() }"))
        assertTrue(act.contains("\"python.insertMainGuard\" to { insertMainGuard() }"))
        val helper = Regex("private fun insertMainGuard\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.scope != \"source.python\") { say(\"python.mainGuard\", \"Insert Main Guard works on .py files\"); return }"))
        assertTrue(helper.contains("if (doc.readOnly) { say(\"python.mainGuard\", \"Read-only: \" + (doc.note ?: \"large file\")); return }"))
        assertTrue(helper.contains("PyMainGuard.insert(doc.content.toString())"))
        assertTrue(helper.contains("say(\"python.mainGuard\", \"A main guard is already present\")"))
        assertTrue(helper.contains("doc.content.replace(0, doc.content.length, out)"))
        assertTrue(helper.contains("say(\"python.mainGuard\", \"Main guard added\")"))
    }
}
