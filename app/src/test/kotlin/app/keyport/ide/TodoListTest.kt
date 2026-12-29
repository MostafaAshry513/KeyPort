package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COPY THE TODO LIST - one `path:line  text` line per marker, the indentation trimmed, the word-bounded marker rule
 * shared with the navigation, and a file with no marker refused.
 */
class TodoListTest {
    private val code = "fun a() {}\n// TODO: fix this\nval todoCount = 0\n    // FIXME later\n"

    @Test fun oneLinePerMarkerWithItsPathAndLine() {
        assertEquals("a.kt:2  // TODO: fix this\na.kt:4  // FIXME later", TodoList.of(code, "a.kt"))
    }

    @Test fun theIndentationIsTrimmed() {
        assertEquals("a.kt:4  // FIXME later", TodoList.of("x\n\n\n    // FIXME later", "a.kt"))
    }

    @Test fun aMarkerInsideAWordIsNotATask() {
        assertNull("todoCount is a variable", TodoList.of("val todoCount = 0\nmastodon", "a.kt"))
    }

    @Test fun noMarkerIsRefused() {
        assertNull(TodoList.of("", "a.kt"))
        assertNull(TodoList.of("fun a() {}\nfun b() {}", "a.kt"))
    }

    @Test fun theLineNumbersAreOneBased() {
        assertEquals("a.kt:1  TODO first", TodoList.of("TODO first", "a.kt"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Copy the TODO List\", id = \"edit.copyTodos\", \"\") { copyTodoList() }"))
        assertTrue(act.contains("\"edit.copyTodos\" to { copyTodoList() }"))
        val helper = Regex("private fun copyTodoList\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("TodoList.of("))
        assertTrue("the file's name is the path", helper.contains("doc.name"))
        assertTrue("the clipboard is written", helper.contains("setClipboard("))
        assertTrue("no marker is said out loud", helper.contains("No TODO"))
    }
}
