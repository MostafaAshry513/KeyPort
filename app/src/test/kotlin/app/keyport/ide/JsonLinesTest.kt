package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: WRAP THE SELECTED LINES AS A JSON ARRAY - one array of strings, escaped by `JsonText` so a quote or a tab stays
 * valid JSON, blank lines dropped, and a selection with nothing to wrap refused.
 */
class JsonLinesTest {
    @Test fun theLinesBecomeOneArrayOfStrings() {
        assertEquals("[\"a\", \"b\", \"c\"]", JsonLines.array("a\nb\nc"))
        assertEquals("[\"only\"]", JsonLines.array("only"))
    }

    @Test fun theEscapingIsJsonTexts() {
        assertEquals("[\"say \\\"hi\\\"\"]", JsonLines.array("say \"hi\""))
        assertEquals("[\"a\\\\b\"]", JsonLines.array("a\\b"))
        assertEquals("[\"a\\tb\"]", JsonLines.array("a\tb"))
    }

    @Test fun blankLinesAndCarriageReturnsAreDropped() {
        assertEquals("[\"a\", \"b\"]", JsonLines.array("a\r\n\r\nb\r\n"))
        assertEquals("the items are trimmed", "[\"a\", \"b\"]", JsonLines.array("  a  \n\tb\t"))
    }

    @Test fun nothingToWrapIsRefused() {
        assertNull(JsonLines.array(""))
        assertNull(JsonLines.array("\n\n"))
        assertNull(JsonLines.array("   \n\t"))
    }

    @Test fun anArrayOfStringsUnwrapsToOneItemPerLine() {
        assertEquals("a\nb\nc", JsonLines.unwrap("[\"a\", \"b\", \"c\"]"))
        assertEquals("escapes come back as characters", "say \"hi\"", JsonLines.unwrap("[\"say \\\"hi\\\"\"]"))
        assertEquals("a multi-line array works too", "a\nb", JsonLines.unwrap("[\n  \"a\",\n  \"b\"\n]"))
    }

    @Test fun anythingButAnArrayOfStringsIsRefused() {
        assertNull("not an array", JsonLines.unwrap("\"a\""))
        assertNull("numbers are not strings", JsonLines.unwrap("[1, 2]"))
        assertNull("mixed", JsonLines.unwrap("[\"a\", 2]"))
        assertNull("nested", JsonLines.unwrap("[[\"a\"]]"))
        assertNull("empty", JsonLines.unwrap("[]"))
        assertNull("broken", JsonLines.unwrap("[\"a\","))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Wrap the Selected Lines as a JSON Array\", \"\") { linesAsJsonArray() }"))
        assertTrue(act.contains("\"edit.linesToJsonArray\" to { linesAsJsonArray() }"))
        assertTrue(act.contains("Cmd(\"Edit: Unwrap a JSON Array into Lines\", \"\") { jsonArrayToLines() }"))
        assertTrue(act.contains("\"edit.jsonArrayToLines\" to { jsonArrayToLines() }"))
        val helper = Regex("private fun linesAsJsonArray\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.linesToJsonArray\", \"Select the lines to wrap first\"); return }"))
        assertTrue(helper.contains("JsonLines.array(ed.text.substring(c.left, c.right))"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"The selection has no lines to wrap\""))
    }
}
