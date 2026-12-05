package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The refusal has to say the part the user can act on: the extension, not the file name.
 *
 * "No runner for تقرير.نص. Add a task in tasks.json" tells someone with a file open nothing they did
 * not already know; "No runner for .نص" says which extension has no runner, and the second sentence
 * says where to add one.
 */
class TasksNoRunnerTest {

    @Test
    fun theMessageNamesTheExtension() {
        assertEquals("No runner for .\u0646\u0635. Add a task in tasks.json", Tasks.noRunnerMessage("\u0645\u0644\u0641.\u0646\u0635"))
        assertEquals("No runner for .txt. Add a task in tasks.json", Tasks.noRunnerMessage("notes.txt"))
        assertEquals("No runner for .txt. Add a task in tasks.json", Tasks.noRunnerMessage("NOTES.TXT"))
    }

    @Test
    fun theMessagePointsAtTasksJson() {
        assertTrue(Tasks.noRunnerMessage("x.txt").contains("tasks.json"))
    }

    @Test
    fun theMessageDoesNotRepeatTheFileName() {
        assertFalse(Tasks.noRunnerMessage("\u062a\u0642\u0631\u064a\u0631.\u0646\u0635").contains("\u062a\u0642\u0631\u064a\u0631"))
    }

    @Test
    fun aFileWithNoExtensionSaysSo() {
        assertEquals("No runner for a file with no extension. Add a task in tasks.json", Tasks.noRunnerMessage("Makefile"))
        assertEquals("No runner for a file with no extension. Add a task in tasks.json", Tasks.noRunnerMessage("run"))
    }
}
