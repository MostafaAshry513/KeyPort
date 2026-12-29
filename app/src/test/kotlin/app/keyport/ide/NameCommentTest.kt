package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT THE FILE NAME AS A COMMENT - the marker comes from CommentSyntax, so Python gets `# name`, Kotlin `// name`,
 * HTML its block delimiters on one line, and a language with neither is refused.
 */
class NameCommentTest {
    @Test fun theMarkerIsTheLanguagesOwn() {
        assertEquals("# notes.py", NameComment.line("source.python", "notes.py"))
        assertEquals("// Main.kt", NameComment.line("source.kotlin", "Main.kt"))
        assertEquals("-- q.sql", NameComment.line("source.sql", "q.sql"))
        assertEquals("<!-- a.md -->", NameComment.line("text.html.markdown", "a.md"))
    }

    @Test fun theNameIsTrimmedAndAnEmptyOneRefused() {
        assertEquals("# notes.py", NameComment.line("source.python", "  notes.py  "))
        assertNull(NameComment.line("source.python", "   "))
        assertNull(NameComment.line("source.python", ""))
    }

    @Test fun aLanguageWithNoCommentSyntaxIsRefused() {
        assertNull(NameComment.line("text.plain", "a.txt"))
        assertNull(NameComment.line(null, "a.txt"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert the File Name as a Comment\", \"\") { insertNameComment() }"))
        assertTrue(act.contains("\"edit.insertNameComment\" to { insertNameComment() }"))
        val helper = Regex("private fun insertNameComment\\(\\) \\{([\\s\\S]{0,2000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val name = DocPath.fileName(doc.name)"))
        assertTrue(helper.contains("NameComment.line(doc.scope, name)"))
        // THE INSERT NOW CARRIES A NEWLINE WHEN THERE IS TEXT AFTER THE CARET: inserted at the start of a non-empty line,
        // `# notes.py` ran into the code and produced `# notes.pyx`. The assertion follows the handler rather than the
        // handler following the assertion.
        assertTrue("the insert is the caret insert", helper.contains("EditOps.insertAtCaret(ed, "))
        assertTrue("and it adds a newline only when there is text after the caret",
            helper.contains("if (tail) text + ") && helper.contains("else text)"))
        assertTrue(helper.contains("\"This language has no comment syntax to put the name in\""))
    }
}
