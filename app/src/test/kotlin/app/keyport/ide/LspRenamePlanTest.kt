package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File

/**
 * The client half of F14's rename and format: given the WorkspaceEdit the server sends back, the file the
 * app writes. No device and no server - the reply is the input, and LspFeatures is the code that turns it
 * into text, so this runs in the unit suite instead of waiting for an emulator.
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

    private fun plan() = LspFeatures.renamePlan(WorkspaceEdit(mapOf(uri to serverEdits)), uri)

    @Test fun threeEditsRenameEveryOccurrence() {
        val p = plan()
        assertEquals("the plan must carry all three edits for $uri", 3, p.current?.size)
        assertTrue("a single-file rename must not touch another file", p.otherFiles.isEmpty())
        val out = LspFeatures.applyEdits(source, p.current!!)
        assertEquals("every occurrence of the old name is gone", 0, Regex("\\bgreet\\b").findAll(out).count())
        assertEquals("and the new name is there three times", 3, Regex("\\bwelcome\\b").findAll(out).count())
        assertEquals("the file is the original with that identifier renamed and nothing else", renamed, out)
    }

    @Test fun oneEditIsNotTheWholeRename() {
        // the file a build applying only the first edit produces (tools/qa/mutations/rename-half.patch)
        val out = LspFeatures.applyEdits(source, plan().current!!.take(1))
        assertEquals(1, Regex("\\bwelcome\\b").findAll(out).count())
        assertEquals(2, Regex("\\bgreet\\b").findAll(out).count())
        assertNotEquals("a half-rename must never pass for a rename", renamed, out)
    }

    @Test fun noEditsLeaveTheFileIdentical() {
        // what the formatter sends for a file that needs no formatting; applying nothing must change nothing,
        // byte for byte. This is the client half of PY6C, whose red comes from a build that rewrites anyway.
        assertEquals(source, LspFeatures.applyEdits(source, emptyList()))
    }

    @Test fun theFormatterLeavesTheBufferAloneWhenThereIsNothingToFormat() {
        // PY6C's other half. The client applies nothing when the server sends nothing (the row above), and the
        // formatter must not invent an edit of its own: the empty-edits branch returns before touching the
        // buffer. tools/qa/mutations/format-reflow.patch is exactly that branch rewriting the text anyway.
        val text = mainSource() ?: return
        val at = text.indexOf("if (edits.isEmpty())")
        assertTrue("lspFormat must keep its nothing-to-format branch", at >= 0)
        val end = text.indexOf("return@runOnUiThread", at)
        assertTrue("the empty-edits branch must return", end > at)
        val branch = text.substring(at, end)
        assertFalse("a file needing no formatting must not be rewritten: ${branch.replace('\n', ' ')}",
            branch.contains("doc.content.replace"))
    }

    private fun mainSource(): String? = listOf(
        File("src/main/kotlin/app/keyport/ide/MainActivity.kt"),
        File("app/src/main/kotlin/app/keyport/ide/MainActivity.kt"),
    ).firstOrNull { it.isFile }.also {
        assumeTrue("MainActivity.kt not found from ${File(".").absolutePath}", it != null)
    }?.readText()

    @Test fun theRenameAppliesEveryEditThePlanCarries() {
        // The truncation mutations/rename-half.patch makes lives in an Activity method, which no unit test can
        // reach, so the call site itself is asserted here: the plan is applied whole.
        val text = mainSource() ?: return
        val at = text.indexOf("val out = LspFeatures.applyEdits(snap, ed)")
        assertTrue("the rename call site must apply the plan's edits", at >= 0)
        val line = text.substring(at, text.indexOf('\n', at))
        assertFalse("the rename must apply every edit the plan carries: $line", line.contains(".take("))
    }
}
