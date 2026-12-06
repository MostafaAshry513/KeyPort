package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The client half of F14's rename and format: given the WorkspaceEdit the server sends back, the text the
 * app writes. No device and no server - the reply is the input, and LspFeatures.applyRename / applyFormat
 * are the code that turns it into text, so this runs in the unit suite instead of waiting for an emulator.
 *
 * The device rows still own the two things this cannot see: whether pylsp answers at all, and whether the
 * save reaches /sdcard (tools/qa/python_lsp_rows.sh, PY4 / PY4C / PY6).
 */
class LspRenamePlanTest {
    private val uri = "file:///sdcard/Download/pylsp.py"

    /** The F14 fixture, as tools/qa/python_lsp_rows.sh pushes it. */
    private val source = listOf(
        "def greet(name):",
        "    \"\"\"Say hello to name.\"\"\"",
        "    return \"hi \" + name",
        "",
        "",
        "def main():",
        "    print(greet(\"world\"))",
        "    greet(\"again\")",
        "",
        "",
        "x=1+2",
    ).joinToString("\n") + "\n"

    /** The same file with the identifier renamed everywhere, which is the only thing a rename may change. */
    private val renamed = source.replace("greet", "welcome")

    private fun edit(line: Int, from: Int, to: Int, text: String) =
        LspTextEdit(LspRange(LspPosition(line, from), LspPosition(line, to)), text)

    /** What pylsp answers for textDocument/rename on the definition: the def and both call sites. */
    private val serverEdits = listOf(
        edit(0, 4, 9, "welcome"),
        edit(6, 10, 15, "welcome"),
        edit(7, 4, 9, "welcome"),
    )

    private fun plan() = WorkspaceEdit(mapOf(uri to serverEdits))

    @Test fun threeEditsRenameEveryOccurrence() {
        val out = LspFeatures.applyRename(source, plan(), uri)
        assertNotNull("a plan carrying edits for this file must produce text", out)
        assertEquals("every occurrence of the old name is gone", 0, Regex("\\bgreet\\b").findAll(out!!).count())
        assertEquals("and the new name is there three times", 3, Regex("\\bwelcome\\b").findAll(out).count())
        assertEquals("the file is the original with that identifier renamed and nothing else", renamed, out)
    }

    @Test fun oneEditIsNotTheWholeRename() {
        // a plan carrying one of the three edits: the state a build that applies part of the plan produces
        val truncated = WorkspaceEdit(mapOf(uri to serverEdits.take(1)))
        val out = LspFeatures.applyRename(source, truncated, uri)
        assertNotNull(out)
        assertEquals(1, Regex("\\bwelcome\\b").findAll(out!!).count())
        assertEquals(2, Regex("\\bgreet\\b").findAll(out).count())
        assertNotEquals("a half-rename must never pass for a rename", renamed, out)
        assertNotEquals("and it must differ from the whole rename", LspFeatures.applyRename(source, plan(), uri), out)
    }

    @Test fun aPlanWithNoEditsForThisFileRenamesNothing() {
        assertNull("edits for another file are not this file's rename",
            LspFeatures.applyRename(source, WorkspaceEdit(mapOf("file:///sdcard/Download/other.py" to serverEdits)), uri))
        assertNull("no reply means no rename", LspFeatures.applyRename(source, null, uri))
    }

    @Test fun nothingToFormatIsNotRewritten() {
        assertNull("an empty edit list is nothing to format", LspFeatures.applyFormat(source, emptyList()))
        assertNull("no reply is nothing to format", LspFeatures.applyFormat(source, null))
        val oneEdit = listOf(edit(10, 0, 5, "x = 1 + 2"))
        assertEquals("a real edit is applied", source.replace("x=1+2", "x = 1 + 2"), LspFeatures.applyFormat(source, oneEdit))
    }
}
