package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The rows the working-tree diff pane draws: line numbers on both sides, +/- markers, notes git would print. */
class WorkingDiffTest {
    private fun d(base: String?, buffer: String, context: Int = 3) = WorkingDiffBuilder.build(base, buffer, context)

    /** The change the view is on: n and N land on a block, and the pane can say which one that is. */
    @Test fun theBlockUnderTheViewIsTheOneNIsOn() {
        val diff = d("a\nb\nc\nd\ne\nf\ng\nh\ni\nj\n", "a\nB\nc\nd\ne\nf\ng\nH\ni\nj\n")
        val starts = diff.changeStarts()
        assertEquals("two hunks", 2, starts.size)
        starts.forEachIndexed { i, s ->
            val b = diff.blockAt(s)
            assertTrue("a block starts at $s", b != null)
            assertEquals(i + 1, b!!.index)
            assertEquals(starts.size, b.count)
            assertEquals(s, b.rows.first)
            assertTrue("the block ends on a changed row", diff.rows[b.rows.last].changed)
        }
        if (starts[0] > 0) assertNull("context above the first block is not a change", diff.blockAt(starts[0] - 1))
        val after = diff.blockAt(starts[0])!!.rows.last + 1
        if (after < starts[1]) assertNull("context between two blocks is not a change", diff.blockAt(after))
    }

    @Test fun identicalFileHasNoRows() {
        val r = d("a\nb\nc\n", "a\nb\nc\n")
        assertTrue(r.empty)
        assertFalse(r.binary)
        assertFalse(r.newFile)
        assertEquals("No changes vs HEAD", r.note)
    }

    @Test fun changedLineShowsContextThenMinusThenPlus() {
        val r = d("a\nb\nc\n", "a\nB\nc\n")
        assertEquals(listOf(DiffKind.CONTEXT, DiffKind.REMOVED, DiffKind.ADDED, DiffKind.CONTEXT), r.rows.map { it.kind })
        assertEquals(DiffRow(1, 1, DiffKind.CONTEXT, "a"), r.rows[0])
        assertEquals(DiffRow(2, null, DiffKind.REMOVED, "b"), r.rows[1])
        assertEquals(DiffRow(null, 2, DiffKind.ADDED, "B"), r.rows[2])
        assertEquals(DiffRow(3, 3, DiffKind.CONTEXT, "c"), r.rows[3])
        assertEquals(1, r.added)
        assertEquals(1, r.removed)
        assertEquals('-', r.rows[1].marker)
        assertEquals('+', r.rows[2].marker)
    }

    @Test fun addedLinesCarryOnlyNewNumbers() {
        val r = d("a\nc\n", "a\nb\nc\n")
        assertEquals(listOf(DiffKind.CONTEXT, DiffKind.ADDED, DiffKind.CONTEXT), r.rows.map { it.kind })
        assertEquals(2, r.rows[1].newLine)
        assertNull(r.rows[1].oldLine)
        assertEquals(1, r.added)
        assertEquals(0, r.removed)
    }

    @Test fun deletedLinesCarryOnlyOldNumbers() {
        val r = d("a\nb\nc\n", "a\nc\n")
        assertEquals(listOf(DiffKind.CONTEXT, DiffKind.REMOVED, DiffKind.CONTEXT), r.rows.map { it.kind })
        assertEquals(2, r.rows[1].oldLine)
        assertNull(r.rows[1].newLine)
        assertEquals(0, r.added)
        assertEquals(1, r.removed)
    }

    @Test fun newFileIsEveryLineAdded() {
        val r = d(null, "x\ny\n")
        assertTrue(r.newFile)
        assertEquals(2, r.rows.size)
        assertEquals(listOf(DiffKind.ADDED, DiffKind.ADDED), r.rows.map { it.kind })
        assertEquals(listOf(1, 2), r.rows.map { it.newLine })
        assertEquals(listOf(null, null), r.rows.map { it.oldLine })
        assertEquals(2, r.added)
    }

    @Test fun newEmptyFileSaysSo() {
        val r = d(null, "")
        assertTrue(r.newFile)
        assertTrue(r.empty)
        assertEquals("New file with no lines yet", r.note)
    }

    @Test fun binaryFileIsNotShownLineByLine() {
        val r = d("a\u0000b\n", "a\u0000c\n")
        assertTrue(r.binary)
        assertTrue(r.empty)
        assertEquals("Binary file: no text diff", r.note)
        assertEquals(0, r.added)
        assertEquals(0, r.removed)
    }

    @Test fun binaryBufferAgainstTextHeadIsBinaryToo() {
        assertTrue(d("a\n", "a\u0000b\n").binary)
    }

    @Test fun missingFinalNewlineInBufferGetsGitNote() {
        val r = d("a\nb\n", "a\nb")
        assertEquals(listOf(DiffKind.CONTEXT, DiffKind.REMOVED, DiffKind.ADDED, DiffKind.NOTE), r.rows.map { it.kind })
        assertEquals("No newline at end of file", r.rows.last().text)
        assertEquals('\\', r.rows.last().marker)
        assertNull(r.rows.last().oldLine)
        assertNull(r.rows.last().newLine)
    }

    @Test fun missingFinalNewlineInHeadGetsGitNote() {
        val r = d("a\nb", "a\nb\n")
        assertEquals(listOf(DiffKind.CONTEXT, DiffKind.REMOVED, DiffKind.NOTE, DiffKind.ADDED), r.rows.map { it.kind })
    }

    @Test fun onlyTheFinalNewlineChangedIsStillADiff() {
        val r = d("a\nb\n", "a\nb")
        assertEquals(1, r.removed)
        assertEquals(1, r.added)
        assertEquals(DiffKind.NOTE, r.rows.last().kind)
    }

    @Test fun crlfHeadAgainstLfBufferIsNoChange() {
        val r = d("a\r\nb\r\nc\r\n", "a\nb\nc\n")
        assertTrue(r.empty)
    }

    @Test fun lineNumbersStayRightAcrossTwoHunks() {
        // old: a b c d e f g h i   new: a B c d e f G h i
        val r = d("a\nb\nc\nd\ne\nf\ng\nh\ni\n", "a\nB\nc\nd\ne\nf\nG\nh\ni\n")
        assertEquals(2, r.added)
        assertEquals(2, r.removed)
        val removed = r.rows.filter { it.kind == DiffKind.REMOVED }
        assertEquals(listOf(2, 7), removed.map { it.oldLine })
        val added = r.rows.filter { it.kind == DiffKind.ADDED }
        assertEquals(listOf(2, 7), added.map { it.newLine })
    }

    @Test fun insertionShiftsTheOldNumberingOfLaterHunks() {
        // one line inserted at the top, then a change at what was old line 3
        val r = d("a\nb\nc\n", "new\na\nb\nC\n")
        val removed = r.rows.filter { it.kind == DiffKind.REMOVED }
        assertEquals(listOf("c"), removed.map { it.text })
        assertEquals(listOf(3), removed.map { it.oldLine })
        val added = r.rows.filter { it.kind == DiffKind.ADDED }
        assertEquals(listOf("new", "C"), added.map { it.text })
        assertEquals(listOf(1, 4), added.map { it.newLine })
    }

    @Test fun closeHunksShareOneContextBlock() {
        val near = d("a\nb\nc\nd\ne\nf\n", "a\nB\nc\nd\nE\nf\n", context = 3)
        val one = near.rows.count { it.kind == DiffKind.CONTEXT && it.text == "c" }
        assertEquals("c sits between the two changes once", 1, one)
        assertEquals(2, near.rows.count { it.kind == DiffKind.REMOVED })
    }

    @Test fun farHunksKeepTheirOwnContext() {
        val far = d("1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n", "1\nX\n3\n4\n5\n6\n7\n8\n9\n10\nY\n12\n", context = 1)
        val contextRows = far.rows.filter { it.kind == DiffKind.CONTEXT }
        assertEquals(listOf("1", "3", "10", "12"), contextRows.map { it.text })
    }

    @Test fun contextZeroShowsOnlyChanges() {
        val r = d("a\nb\nc\n", "a\nB\nc\n", context = 0)
        assertEquals(listOf(DiffKind.REMOVED, DiffKind.ADDED), r.rows.map { it.kind })
    }

    @Test fun changeStartsListEachBlockOnce() {
        val one = d("a\nb\nc\n", "a\nB\nc\n")
        assertEquals(1, one.changeStarts().size)
        val two = d("a\nb\nc\nd\ne\n", "a\nB\nc\nD\nE\n")
        assertEquals(2, two.changeStarts().size)
    }

    @Test fun nextChangeWrapsAround() {
        val r = d("a\nb\nc\nd\ne\nf\ng\n", "a\nB\nc\nd\ne\nf\nG\n", context = 1)
        val s = r.changeStarts()
        assertEquals(2, s.size)
        assertEquals(s[1], r.nextChange(s[0], true))
        assertEquals(s[0], r.nextChange(s[1], true))
        assertEquals(s[1], r.nextChange(s[0], false))
        assertEquals(s[0], r.nextChange(s[1], false))
    }

    @Test fun emptyBufferDeletesEveryLine() {
        val r = d("a\nb\n", "")
        assertEquals(2, r.removed)
        assertEquals(0, r.added)
        assertTrue(r.rows.all { it.kind == DiffKind.REMOVED })
    }

    @Test fun hugeFileIsCappedWithANote() {
        val old = (1..30000).joinToString("\n") { "a$it" } + "\n"
        val new = (1..30000).joinToString("\n") { "b$it" } + "\n"
        val r = d(old, new)
        assertTrue("rows capped: ${r.rows.size}", r.rows.size <= WorkingDiffBuilder.MAX_ROWS)
        assertTrue(r.note.contains("first"))
    }
}
