package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: TRANSFORM TO camelCase / PascalCase / snake_case / kebab-case / CONSTANT_CASE - one word split shared by every
 * style (humps, acronyms, digits, every non-alphanumeric separator), one output line per input line, CRLF kept, and the
 * two refusals told apart: already in that style vs nothing to convert.
 */
class CaseConvertTest {
    @Test fun theWordsAreFoundThroughHumpsAcronymsAndSeparators() {
        assertEquals(listOf("my", "Widget", "Name"), CaseConvert.words("myWidgetName"))
        assertEquals("an acronym stays one word", listOf("HTTP", "Server"), CaseConvert.words("HTTPServer"))
        assertEquals("a trailing acronym stays one word", listOf("user", "ID"), CaseConvert.words("userID"))
        assertEquals(
            "every non-alphanumeric character separates",
            listOf("my", "widget", "name", "txt"),
            CaseConvert.words("my_widget-name.txt"),
        )
        assertEquals(listOf("my", "widget", "name"), CaseConvert.words("  my  widget\tname  "))
        assertEquals("digits stay in the word they follow", listOf("user2", "Name"), CaseConvert.words("user2Name"))
        assertEquals(listOf("v1", "9"), CaseConvert.words("v1.9"))
        assertEquals(emptyList<String>(), CaseConvert.words("   "))
        assertEquals(emptyList<String>(), CaseConvert.words(""))
    }

    @Test fun everyStyleIsTheSameWordsJoinedItsOwnWay() {
        val source = "my widget name"
        assertEquals("myWidgetName", CaseConvert.convert(source, CaseConvert.Style.CAMEL))
        assertEquals("MyWidgetName", CaseConvert.convert(source, CaseConvert.Style.PASCAL))
        assertEquals("my_widget_name", CaseConvert.convert(source, CaseConvert.Style.SNAKE))
        assertEquals("my-widget-name", CaseConvert.convert(source, CaseConvert.Style.KEBAB))
        assertEquals("MY_WIDGET_NAME", CaseConvert.convert(source, CaseConvert.Style.CONSTANT))
        // The other direction: the humps are what makes snake_case of a camelCase name possible at all.
        assertEquals(
            "user_id",
            CaseConvert.convert("userID", CaseConvert.Style.SNAKE),
        )
        assertEquals("MyWidgetName", CaseConvert.convert("my_widget_name", CaseConvert.Style.PASCAL))
        assertEquals("a pasted path converts in one step", "storage_emulated_0_notes_txt",
            CaseConvert.convert("/storage/emulated/0/notes.txt", CaseConvert.Style.SNAKE))
        assertEquals("v1_9", CaseConvert.convert("v1.9", CaseConvert.Style.SNAKE))
    }

    @Test fun oneInputLineIsOneOutputLineAndABlankLineSurvives() {
        assertEquals(
            "my_widget\n\nsecond_one",
            CaseConvert.convert("my widget\n\nsecond one", CaseConvert.Style.SNAKE),
        )
        assertEquals("a CRLF file keeps its line endings", "my_widget\r\nx_y\r",
            CaseConvert.convert("my widget\r\nx y\r", CaseConvert.Style.SNAKE))
        assertEquals("a line with no letters or digits is left exactly as it was", "- - -\nmy_widget",
            CaseConvert.convert("- - -\nmy widget", CaseConvert.Style.SNAKE))
    }

    @Test fun alreadyInThatStyleAndNothingToConvertAreDifferentRefusals() {
        assertNull(CaseConvert.convert("my_widget_name", CaseConvert.Style.SNAKE))
        assertNull(CaseConvert.convert("myWidgetName", CaseConvert.Style.CAMEL))
        assertNull(CaseConvert.convert("", CaseConvert.Style.KEBAB))
        assertNull("nothing but separators has no word to re-case", CaseConvert.convert("  \n\t--  ", CaseConvert.Style.SNAKE))
        assertTrue(CaseConvert.hasWords("a-b"))
        assertFalse("spaces alone are the 'nothing to convert' sentence", CaseConvert.hasWords(" \n\t-- "))
        assertEquals("the labels are what the row and the status line say", "CONSTANT_CASE",
            CaseConvert.Style.CONSTANT.label)
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val rows = listOf(
            "Cmd(\"Edit: Transform to camelCase\", \"\") { transformCase(\"edit.toCamel\", CaseConvert.Style.CAMEL) }",
            "Cmd(\"Edit: Transform to PascalCase\", \"\") { transformCase(\"edit.toPascal\", CaseConvert.Style.PASCAL) }",
            "Cmd(\"Edit: Transform to snake_case\", \"\") { transformCase(\"edit.toSnake\", CaseConvert.Style.SNAKE) }",
            "Cmd(\"Edit: Transform to kebab-case\", \"\") { transformCase(\"edit.toKebab\", CaseConvert.Style.KEBAB) }",
            "Cmd(\"Edit: Transform to CONSTANT_CASE\", \"\") { transformCase(\"edit.toConstant\", CaseConvert.Style.CONSTANT) }",
        )
        rows.forEach { assertTrue("palette row missing: $it", act.contains(it)) }
        rows.forEach { row ->
            val id = Regex("transformCase\\(\"(edit\\.[a-zA-Z]+)\"").find(row)!!.groupValues[1]
            assertTrue("$id is not reachable by id", act.contains("\"$id\" to { transformCase(\"$id\","))
        }
        val helper = Regex("private fun transformCase\\(id: String, style: CaseConvert.Style\\) \\{([\\s\\S]{0,2400}?)\\n    }")
            .find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no handler body found", helper.isNotEmpty())
        assertTrue("the word at the caret is the widening", helper.contains("ed.selectWord(first.leftLine, first.leftColumn)"))
        assertTrue(helper.contains("if (!c.isSelected) { say(id, \"Select the identifier to convert first\"); return }"))
        assertTrue(helper.contains("CaseConvert.convert(sel, style)"))
        assertTrue("the two refusals are different sentences",
            helper.contains("if (CaseConvert.hasWords(sel)) \"Already \" + style.label else \"Nothing to convert\""))
        assertTrue("one batch edit", helper.contains("t.beginBatchEdit()"))
        assertTrue("the result stays selected", helper.contains("ed.setSelectionRegion(p.line, p.column, q.line, q.column)"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}
