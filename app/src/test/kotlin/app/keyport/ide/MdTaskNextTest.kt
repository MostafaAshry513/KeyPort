package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: CONTINUE TASK LIST - the next checklist item below a task line, shaped by a pure helper.
 *
 * Bullets keep the same indent and mark; ordered items increment their number; a task inside a fenced code block and
 * a non-task line are refused rather than guessed at. The command inserts the marker (newline + marker) below the
 * caret line, puts the caret at the marker's end, marks the doc dirty and reports the new item.
 */
class MdTaskNextTest {
    @Test fun bulletsContinueWithTheSameIndentAndMarker() {
        assertEquals("- [ ] ", MdTaskNext.continuation("- [ ] first", 0))
        assertEquals("  * [ ] ", MdTaskNext.continuation("  * [x] done", 0))
        assertEquals("\t+ [ ] ", MdTaskNext.continuation("\t+ [X] plus", 0))
    }

    @Test fun orderedItemsIncrementTheirNumberAndKeepTheirSeparator() {
        assertEquals("1. [ ] ", MdTaskNext.continuation("0. [x] zero", 0))
        assertEquals("10. [ ] ", MdTaskNext.continuation("9. [ ] nine", 0))
        assertEquals("  3) [ ] ", MdTaskNext.continuation("  2) [x] two", 0))
    }

    @Test fun aFencedBoxAndANonTaskLineAreRefused() {
        val doc = "intro\n```\n- [ ] code, not a task\n```\n- [ ] real"
        assertNull(MdTaskNext.continuation(doc, 2))
        assertEquals("- [ ] ", MdTaskNext.continuation(doc, 4))
        assertNull(MdTaskNext.continuation("plain prose", 0))
        assertNull(MdTaskNext.continuation("- [ ] item", 5))
        assertNull(MdTaskNext.continuation("- [ ] item", -1))
    }

    @Test fun anOrderedNumberAtTheLimitIsRefusedRatherThanOverflowing() {
        assertNull(MdTaskNext.continuation("999999999. [ ] huge", 0))
    }

    @Test fun theEditorInsertAndThePaletteRowAreWired() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Continue Task List\", \"\") { continueTaskList() }"))
        assertTrue(act.contains("\"markdown.nextTask\" to { continueTaskList() }"))
        val handler = Regex("private fun continueTaskList\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("shapes through the pure helper", handler.contains("MdTaskNext.continuation(ed.text.toString(), line)"))
        assertTrue("refuses a non-task line out loud", handler.contains("say(\"markdown.nextTask\", \"Put the caret on a Markdown task item first\")"))
        assertTrue("inserts a newline + marker at the line end", handler.contains("t.insert(line, atCol, \"\\n\" + marker)"))
        assertTrue("caret at the end of the new marker", handler.contains("ed.setSelection(line + 1, marker.length)"))
        assertTrue("marks the document dirty", handler.contains("doc.dirty = true"))
    }

    @Test fun anExistingListMarkerKeepsItsShapeAndGetsACheckbox() {
        assertEquals("- [ ] item", MdTaskNext.newItem("- item", 0))
        assertEquals("  * [ ] item", MdTaskNext.newItem("  * item", 0))
        assertEquals("1. [ ] item", MdTaskNext.newItem("1. item", 0))
        assertEquals("2) [ ] item", MdTaskNext.newItem("2) item", 0))
    }

    @Test fun plainTextGetsABulletTaskAtTheSameIndent() {
        assertEquals("- [ ] buy milk", MdTaskNext.newItem("buy milk", 0))
        assertEquals("  - [ ] buy milk", MdTaskNext.newItem("  buy milk", 0))
    }

    @Test fun newItemRefusesAnExistingTaskAFenceAndAnOutOfRangeLine() {
        assertNull(MdTaskNext.newItem("- [ ] already", 0))
        assertNull(MdTaskNext.newItem("```\n- item\n```", 1))
        assertNull(MdTaskNext.newItem("text", 5))
        assertNull(MdTaskNext.newItem("text", -1))
    }

    @Test fun theMakeTaskRowAndBindableIdReachTheHandler() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Make Task Item\", \"\") { makeMarkdownTask() }"))
        assertTrue(act.contains("\"markdown.makeTask\" to { makeMarkdownTask() }"))
        val handler = Regex("private fun makeMarkdownTask\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("shapes through the pure helper", handler.contains("MdTaskNext.newItem(ed.text.toString(), line)"))
        assertTrue("refuses an existing task / fence out loud", handler.contains("say(\"markdown.makeTask\", \"This line is already a task or inside a code fence\")"))
        assertTrue("replaces the caret line", handler.contains("t.replace(line, 0, line, before.length, after)"))
        assertTrue("caret at the line end", handler.contains("ed.setSelection(line, after.length)"))
        assertTrue("marks the document dirty", handler.contains("doc.dirty = true"))
    }

}
