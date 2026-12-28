package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: TOGGLE EVERY TASK IN THE SELECTION - every task box in the selected lines one way: all ticked when any is
 * unticked, all unticked when every one already is. Non-task lines and fenced code are untouched.
 */
class MdTasksTest {
    private fun apply(content: String, first: Int, last: Int): String {
        val edits = MdTasks.plan(content, first, last) ?: return content
        val sb = StringBuilder(content)
        for (e in edits.asReversed()) sb.replace(e.start, e.end, e.text)
        return sb.toString()
    }

    @Test fun aMixedListIsTickedAllTheWay() {
        val doc = "- [ ] one\n- [x] two\n- [ ] three"
        assertEquals("- [x] one\n- [x] two\n- [x] three", apply(doc, 0, 2))
        assertEquals(true, MdTasks.plan(doc, 0, 2)!!.first().ticked)
    }

    @Test fun aFullyTickedListIsUnticked() {
        val doc = "- [x] one\n- [X] two"
        assertEquals("- [ ] one\n- [ ] two", apply(doc, 0, 1))
        assertEquals(false, MdTasks.plan(doc, 0, 1)!!.first().ticked)
    }

    @Test fun onlyTaskLinesAreTouched() {
        val doc = "- plain bullet\n- [ ] task\nparagraph"
        assertEquals("- plain bullet\n- [x] task\nparagraph", apply(doc, 0, 2))
        assertEquals(1, MdTasks.plan(doc, 0, 2)!!.size)
    }

    @Test fun fencedCodeIsSkippedAndNoTaskIsRefused() {
        val doc = "```\n- [ ] not a task\n```\n- [ ] real"
        assertEquals("nothing inside the fence changes", 1, MdTasks.plan(doc, 0, 3)!!.size)
        assertNull(MdTasks.plan("just prose", 0, 0))
        assertNull(MdTasks.plan("", 0, 0))
    }

    @Test fun theIndentationAndNumberedFormsAreRecognised() {
        val doc = "  1. [ ] nested\n\t* [ ] tabbed"
        assertEquals("  1. [x] nested\n\t* [x] tabbed", apply(doc, 0, 1))
    }

    @Test fun anEmptyTaskListIsOneMarkerPerLine() {
        assertEquals("- [ ] ", MdTasks.insert(1))
        assertEquals("- [ ] \n- [ ] \n- [ ] ", MdTasks.insert(3))
        assertEquals("the count is clamped", MdTasks.MAX_INSERT, MdTasks.insert(999).split("\n").size)
        assertEquals("and so is a zero", 1, MdTasks.insert(0).split("\n").size)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Every Task in the Selection\", \"\") { toggleTasksInSelection() }"))
        assertTrue(act.contains("\"markdown.toggleTasks\" to { toggleTasksInSelection() }"))
        assertTrue(act.contains("Cmd(\"Markdown: Insert a Task List...\", \"\") { insertMarkdownTasks() }"))
        assertTrue(act.contains("\"markdown.insertTasks\" to { insertMarkdownTasks() }"))
        val helper = Regex("private fun toggleTasksInSelection\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTasks.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))"))
        assertTrue(helper.contains("for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No task items in the selection\""))
    }
}
