package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT SNIPPET AND STEP ITS FIELDS - the snippet packs reachable from the palette, with next/previous field
 * commands because a phone has no Tab key for either triggering or walking tab stops.
 *
 * The insertion goes through SnippetEngine.insert/contextFor for expansion and stop placement, applies only the
 * expanded body to the editor, then starts a SnippetSession on the first stop (the same session object the Tab path
 * uses). The palette list and the two stepping commands are read from the handler source; SnippetEngine's own tests
 * pin expansion, variables and stop placement.
 */
class SnippetPaletteTest {
    @Test fun theThreePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert Snippet...\", \"\") { insertSnippetPalette() }"))
        assertTrue(act.contains("Cmd(\"Edit: Next Snippet Field\", \"\") { snippetFieldStep(false) }"))
        assertTrue(act.contains("Cmd(\"Edit: Previous Snippet Field\", \"\") { snippetFieldStep(true) }"))
        assertTrue(act.contains("\"edit.insertSnippet\" to { insertSnippetPalette() }"))
        assertTrue(act.contains("\"edit.nextSnippetField\" to { snippetFieldStep(false) }"))
        assertTrue(act.contains("\"edit.prevSnippetField\" to { snippetFieldStep(true) }"))
    }

    @Test fun thePaletteListsTheFilesLanguagePackAndRefusesAnEmptyOne() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val handler = Regex("private fun insertSnippetPalette\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no editor is refused with a message", handler.contains("say(\"edit.insertSnippet\", \"No editor to insert into\")"))
        assertTrue("no file is refused with a message", handler.contains("say(\"edit.insertSnippet\", \"No file is open\")"))
        assertTrue("reads the pack for the file's language", handler.contains("Snippets.forLanguage(Snippets.languageForFile(doc.name))"))
        assertTrue("an empty pack is refused with a message", handler.contains("say(\"edit.insertSnippet\", \"No snippets for this file type\")"))
        assertTrue("lists rows that insert the chosen body", handler.contains("PRow(s.prefix + \"  \" + s.name) { insertSnippetAt(ed, doc, s.body) }"))
        assertTrue("the list title names the count", handler.contains("Snippets (\${list.size}) - Enter inserts at the caret"))
    }

    @Test fun insertionExpandsAtTheCaretOrSelectionAndStartsASession() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun insertSnippetAt\\(ed: KpEditor, doc: Doc, body: String\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("replaces the selection or inserts at the caret", helper.contains("val start = minOf(c.left, c.right)") && helper.contains("val end = maxOf(c.left, c.right)"))
        assertTrue("builds context with the selection", helper.contains("SnippetEngine.contextFor(doc.uri?.path ?: doc.name, text, start,"))
        assertTrue("expands through the engine", helper.contains("SnippetEngine.insert(text, start, end, body, ctx)"))
        assertTrue("applies only the inserted body to the editor", helper.contains("val inserted = res.text.substring(res.replacedStart, res.replacedEnd)") && helper.contains("t.replace(p.line, p.column, q.line, q.column, inserted)"))
        assertTrue("starts a session on the first stop", helper.contains("val ns = SnippetSession(res.stops)") && helper.contains("ns.next()") && helper.contains("snippetSession = ns"))
        assertTrue("focuses the first stop", helper.contains("selectRange(res.cursor, res.selectionEnd)"))
        assertTrue("a finished session is cleared", helper.contains("if (res.stops.size <= 1 || ns.finished) snippetSession = null"))
        assertTrue("the applying guard keeps the placement out of the session", helper.contains("applyingSnippet = true") && helper.contains("applyingSnippet = false"))
    }

    @Test fun theFieldCommandsRequireAnActiveSessionAndStepThroughSnippetTab() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun snippetFieldStep\\(back: Boolean\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no session is refused with a message", helper.contains("say(\"edit.snippetField\", \"No snippet fields are active\")"))
        assertTrue("steps through the existing session path", helper.contains("if (!snippetTab(back)) say(\"edit.snippetField\""))
        assertTrue("names the missing direction", helper.contains("No previous snippet field") && helper.contains("No next snippet field"))
    }
}
