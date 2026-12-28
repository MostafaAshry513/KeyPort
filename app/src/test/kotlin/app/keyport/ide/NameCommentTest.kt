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
        val helper = Regex("private fun insertNameComment\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val name = DocPath.fileName(doc.name)"))
        assertTrue(helper.contains("NameComment.line(doc.scope, name)"))
        assertTrue(helper.contains("EditOps.insertAtCaret(ed, text)"))
        assertTrue(helper.contains("\"This language has no comment syntax to put the name in\""))
    }
}
