package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PYTHON: INSERT SHEBANG - prefix `#!/usr/bin/env python3` at the very start, keep existing bytes untouched and refuse
 * a file that already starts with `#!`. The command refuses non-Python/read-only tabs and replaces the content in one
 * edit; wiring is read from the source.
 */
class PyShebangTest {
    @Test fun theShebangIsInsertedAtTheStartAndExistingContentIsKept() {
        assertEquals("#!/usr/bin/env python3\n", PyShebang.insert(""))
        assertEquals("#!/usr/bin/env python3\nprint(1)\n", PyShebang.insert("print(1)\n"))
        assertEquals("#!/usr/bin/env python3\n  x = 1", PyShebang.insert("  x = 1"))
    }

    @Test fun aFileThatAlreadyHasAShebangIsRefused() {
        assertNull(PyShebang.insert("#!/bin/sh\n# python follows\n"))
        assertNull(PyShebang.insert("#!/usr/bin/python3\n"))
    }

    @Test fun thePaletteRowAndHandlerAreWired() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Python: Insert Shebang\", \"\") { insertShebang() }"))
        assertTrue(act.contains("\"python.insertShebang\" to { insertShebang() }"))
        val helper = Regex("private fun insertShebang\\(\\) \\{([\\s\\S]{0,800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.scope != \"source.python\") { say(\"python.shebang\", \"Insert Shebang works on .py files\"); return }"))
        assertTrue(helper.contains("if (doc.readOnly) { say(\"python.shebang\", \"Read-only: \" + (doc.note ?: \"large file\")); return }"))
        assertTrue(helper.contains("PyShebang.insert(doc.content.toString())"))
        assertTrue(helper.contains("say(\"python.shebang\", \"A shebang is already present\")"))
        assertTrue(helper.contains("doc.content.replace(0, doc.content.length, out)"))
        assertTrue(helper.contains("say(\"python.shebang\", \"Shebang added\")"))
    }
}
