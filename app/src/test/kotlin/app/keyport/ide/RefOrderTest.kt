package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The references list's order: the declaration first, then every other site by file, line and column.
 *
 * THE FIRST CASE IS THE ONE THE BOX MEASURED. On 3de8c648, on the fixture lsp_refs_rows.sh builds, the list drew
 * app.py:1:17 (the import) above lib.py:1:5 (the definition). That is exactly what sorting by uri does, and it is the
 * order this rule replaces.
 */
class RefOrderTest {

    private fun order(flags: List<Boolean>, files: List<String>, lines: List<Int>, cols: List<Int>) =
        RefOrder.order(flags, files, lines, cols)

    @Test fun `the definition in a later-named file is drawn first`() {
        // app.py:1:17 the import, app.py:6:5 and app.py:7:5 the calls, lib.py:1:5 the definition - as the server sent them.
        val flags = listOf(false, false, false, true)
        val files = listOf("primary:app.py", "primary:app.py", "primary:app.py", "primary:lib.py")
        val lines = listOf(0, 5, 6, 0)
        val cols = listOf(16, 4, 4, 4)
        assertEquals(listOf(3, 0, 1, 2), order(flags, files, lines, cols))
    }

    @Test fun `with no definition answered the rule is file, line and column`() {
        // THE DEGRADED CASE, said out loud: every flag false is what the caller passes when textDocument/definition
        // answered nothing, and the list must still be stable and comparable between two runs.
        val flags = listOf(false, false, false)
        val files = listOf("primary:lib.py", "primary:app.py", "primary:app.py")
        val lines = listOf(0, 6, 5)
        val cols = listOf(4, 4, 4)
        assertEquals(listOf(2, 1, 0), order(flags, files, lines, cols))
    }

    @Test fun `within one line the column decides`() {
        val flags = listOf(false, false)
        val files = listOf("primary:app.py", "primary:app.py")
        val lines = listOf(0, 0)
        val cols = listOf(16, 4)
        assertEquals(listOf(1, 0), order(flags, files, lines, cols))
    }

    @Test fun `two declarations at one position keep the order they arrived in`() {
        // A STABLE sort, and the case that shows it: two definition locations the server reported for the same site have
        // equal keys, so nothing but stability decides their order - and a rule that reversed equal keys would shuffle a
        // server's answer without saying so.
        val flags = listOf(true, true)
        val files = listOf("primary:lib.py", "primary:lib.py")
        val lines = listOf(1, 1)
        val cols = listOf(0, 0)
        assertEquals(listOf(0, 1), order(flags, files, lines, cols))
    }

    @Test fun `the declaration comes first even when another file sorts before it`() {
        val flags = listOf(false, true)
        val files = listOf("primary:aaa.py", "primary:zzz.py")
        val lines = listOf(0, 0)
        val cols = listOf(0, 0)
        assertEquals(listOf(1, 0), order(flags, files, lines, cols))
    }

    @Test fun `an empty answer has no order`() {
        assertTrue(order(emptyList(), emptyList(), emptyList(), emptyList()).isEmpty())
    }

    @Test fun `four lists that describe different answers are refused, not zipped short`() {
        // A rule that silently zipped to the shortest list would drop sites from the drawn list and still look right.
        var refused = false
        try {
            order(listOf(true), listOf("a", "b"), listOf(0, 0), listOf(0, 0))
        } catch (e: IllegalArgumentException) {
            refused = true
        }
        assertTrue("a length mismatch has to be refused", refused)
    }

    @Test fun `a confirmed declaration adds nothing to the title`() {
        assertEquals("", RefOrder.orderNote(true))
    }

    @Test fun `an unanswered declaration says which order the list is in`() {
        // The title is what a reader sees when the list is drawn without the declaration, so it names the order that WAS
        // used rather than staying silent: a silent fallback reads as a confirmed one.
        val note = RefOrder.orderNote(false)
        assertTrue(note.contains("file, line, column"))
        assertTrue(note.contains("did not answer"))
    }

    @Test fun `the declaration deadline is far below the command's own timeout`() {
        // Measured on the installed server: 0.9-1.4 ms warm. The deadline is generous against that and still short enough
        // that a stalled server costs a reorder, not a list - so it must stay well under the 5000 ms the other calls use.
        assertTrue(RefOrder.DECL_TIMEOUT_MS in 100..1500)
        assertTrue(RefOrder.DECL_TIMEOUT_MS < 5000)
    }
}
