package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GO: NEXT / PREVIOUS TODO - the marker is a WORD and not a substring, the four markers are recognised case-insensitively,
 * the search starts at the next line and does not wrap, and nothing to find is refused.
 */
class TodoNavTest {
    private val code = "fun a() {}\n// TODO: fix this\nval todoCount = 0\n// fixme later\nfun b() {}\n"

    @Test fun theNextMarkerIsFoundWithItsName() {
        assertEquals(1 to "TODO", TodoNav.step(code, 0, true))
        assertEquals(3 to "FIXME", TodoNav.step(code, 1, true))
    }

    @Test fun aMarkerInsideAWordIsNotAMarker() {
        assertEquals("todoCount is a variable, not a task", 3 to "FIXME", TodoNav.step(code, 1, true))
        assertNull(TodoNav.markerIn("val todoCount = 0"))
        assertNull(TodoNav.markerIn("mastodon"))
        assertEquals("TODO:", "TODO", TodoNav.markerIn("// TODO: x"))
        assertEquals("TODO(me)", "TODO", TodoNav.markerIn("// TODO(me) x"))
    }

    @Test fun aMarkerInsideAStringLiteralIsNotAMarker() {
        assertNull("data is not a note", TodoNav.markerIn("val s = \"TODO\""))
        assertNull(TodoNav.markerIn("val s = 'FIXME'"))
        assertNull(TodoNav.markerIn("val s = `HACK`"))
        assertNull("an escaped quote keeps the span open", TodoNav.markerIn("val s = \"a\\\"TODO\""))
        assertEquals("a marker after the string closes is a marker", "TODO", TodoNav.markerIn("val s = \"x\" // TODO: y"))
        assertEquals("a marker in a comment with a string in it", "TODO", TodoNav.markerIn("// TODO: use \"x\""))
    }

    @Test fun aMarkerInsideAMultiLineStringIsNotAMarker() {
        val py = "s = \"\"\"\nTODO: not a task\n\"\"\"\n# TODO: a task\n"
        assertEquals("the marker after the block is the first task", 3 to "TODO", TodoNav.step(py, 0, true))
        // THE STATED APPROXIMATION, PINNED: a backtick template literal is tracked like a single quote, so it does NOT
        // span lines and the marker inside it IS reported. The test says so rather than pretending otherwise.
        val js = "const t = `\nFIXME: not a task\n`;\n// FIXME: a task\n"
        assertEquals("a backtick literal spanning lines is not modelled, and this is the documented limit",
            1 to "FIXME", TodoNav.step(js, 0, true))
    }

    @Test fun aSingleQuoteDoesNotSwallowTheRestOfTheFile() {
        val code = "x = 'unterminated\n// TODO: a task\n"
        assertEquals(1 to "TODO", TodoNav.step(code, 0, true))
    }

    @Test fun theFileMaskIsPerLineAndTripleAware() {
        val masks = TodoNav.masks(listOf("a \"b\"", "\"\"\"", "TODO", "\"\"\""))
        assertEquals(listOf(false, false, true, true, true), masks[0].toList())
        assertEquals("the line inside a triple-quoted block is all inside", listOf(true, true, true, true), masks[2].toList())
    }

    @Test fun theQuotedMaskIsPerLineAndDocumented() {
        val mask = TodoNav.quotedMask("a \"b\" c")
        assertEquals(listOf(false, false, true, true, true, false, false), mask.toList())
    }

    @Test fun theCaseIsIgnored() {
        assertEquals("TODO", TodoNav.markerIn("todo"))
        assertEquals("TODO", TodoNav.markerIn("Todo"))
        assertEquals("FIXME", TodoNav.markerIn("FixMe"))
        assertEquals("HACK", TodoNav.markerIn("hack"))
        assertEquals("XXX", TodoNav.markerIn("xxx"))
    }

    @Test fun itDoesNotWrap() {
        assertEquals(1 to "TODO", TodoNav.step(code, 3, false))
        assertNull("nothing below the last marker", TodoNav.step(code, 3, true))
        assertNull("nothing above the first marker", TodoNav.step(code, 1, false))
    }

    @Test fun nothingToFindIsRefused() {
        assertNull(TodoNav.step("", 0, true))
        assertNull(TodoNav.step("fun a() {}\nfun b() {}", 0, true))
        assertNull(TodoNav.markerIn(""))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Next TODO / FIXME\", id = \"go.nextTodo\", \"\") { stepTodo(true) }"))
        assertTrue(act.contains("Cmd(\"Go: Previous TODO / FIXME\", id = \"go.prevTodo\", \"\") { stepTodo(false) }"))
        assertTrue(act.contains("\"go.nextTodo\" to { stepTodo(true) }"))
        assertTrue(act.contains("\"go.prevTodo\" to { stepTodo(false) }"))
        val helper = Regex("private fun stepTodo\\(forward: Boolean\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("TodoNav.step("))
        assertTrue("the caret is moved", helper.contains("jumpToLine("))
        assertTrue("nothing to find is said out loud", helper.contains("No TODO"))
    }
}
