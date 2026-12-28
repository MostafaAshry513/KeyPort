package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE: COPY THE SELECTION'S LINE RANGE - `path:40-52`, or `path:40` for one line, 1-based and always smaller first.
 */
class CopyRangeRefTest {
    @Test fun aRangeIsWrittenFromTheSmallerNumber() {
        assertEquals("notes.md:40-52", DocPath.rangeRef(null, "notes.md", 39, 51))
        assertEquals("a backwards selection reads the same", "notes.md:40-52", DocPath.rangeRef(null, "notes.md", 51, 39))
    }

    @Test fun oneLineIsJustTheNumber() {
        assertEquals("notes.md:40", DocPath.rangeRef(null, "notes.md", 39, 39))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Copy the Selection's Line Range\", \"\") { copySelectionRangeRef() }"))
        assertTrue(act.contains("\"file.copyRangeRef\" to { copySelectionRangeRef() }"))
        val helper = Regex("private fun copySelectionRangeRef\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("DocPath.rangeRef(doc.uri?.toString(), doc.name, c.leftLine, c.rightLine)"))
        assertTrue(helper.contains("setClipboard(ref)"))
    }
}
