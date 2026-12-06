package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class PureLogicTest {
    @Test fun findFreshTypingReplaces() {
        val f = FindField(); f.text = "foo"; f.open()
        f.type('b'); assertEquals("b", f.text)
        f.type('c'); assertEquals("bc", f.text)
    }

    @Test fun findFreshBackspaceClears() {
        val f = FindField(); f.text = "foo"; f.open()
        f.backspace(); assertEquals("", f.text)
        f.type('x'); f.backspace(); assertEquals("", f.text)
    }

    @Test fun findOpenWithSelectionUsesIt() {
        val f = FindField(); f.text = "old"; f.open("sel")
        assertEquals("sel", f.text); f.type('z'); assertEquals("z", f.text)
        val g = FindField(); g.text = "old"; g.open("a\nb"); assertEquals("old", g.text)
    }

    @Test fun findOpenEmptyIsNotFresh() {
        val f = FindField(); f.open(); assertFalse(f.fresh); f.type('a'); assertEquals("a", f.text)
    }

    @Test fun findCtrlASelectsWholeFieldThenTypingReplaces() {
        val f = FindField(); f.text = "foo"; f.fresh = false
        f.selectAll(); assertTrue(f.fresh)
        f.type('b'); assertEquals("b", f.text); assertFalse(f.fresh)
    }

    @Test fun findCtrlASelectsThenBackspaceClears() {
        val f = FindField(); f.text = "foo"; f.selectAll()
        f.backspace(); assertEquals("", f.text); assertFalse(f.fresh)
    }

    @Test fun findSelectAllOnEmptyFieldSelectsNothing() {
        val f = FindField(); f.selectAll(); assertFalse(f.fresh)
    }

    @Test fun findClearSelectionDropsIt() {
        val f = FindField(); f.text = "foo"; f.selectAll(); f.clearSelection()
        assertFalse(f.fresh); f.type('b'); assertEquals("foob", f.text)
    }

    @Test fun findCopyReturnsWholeField() {
        val f = FindField(); f.text = "foo"; assertEquals("foo", f.copyText())
        f.selectAll(); assertEquals("foo", f.copyText())
    }

    @Test fun findCutEmptiesField() {
        val f = FindField(); f.text = "foo"; f.selectAll()
        assertEquals("foo", f.copyText()); f.cut()
        assertEquals("", f.text); assertFalse(f.fresh)
    }

    @Test fun findPasteReplacesSelectionOrAppends() {
        val f = FindField(); f.text = "foo"; f.selectAll()
        f.paste("bar"); assertEquals("bar", f.text); assertFalse(f.fresh)
        f.paste("baz"); assertEquals("barbaz", f.text)
        val g = FindField(); g.text = "foo"; g.paste(""); assertEquals("foo", g.text)
    }

    @Test fun pdbCommandNoBreakpoints() {
        assertEquals("python3 -m pdb '/tmp/a.py'", Pdb.command("/tmp/a.py", emptyList()))
    }

    @Test fun pdbCommandBreakpointsAreOneBasedAndContinue() {
        assertEquals("python3 -m pdb -c 'b /tmp/a.py:4' -c 'b /tmp/a.py:11' -c continue '/tmp/a.py'", Pdb.command("/tmp/a.py", listOf(3, 10)))
    }

    @Test fun pdbCommandQuotesPath() {
        assertTrue(Pdb.command("/tmp/it's.py", listOf(0)).contains("'\\''"))
    }

    @Test fun scrollKeepsSelectionVisible() {
        assertEquals(0, ScrollMath.keepInView(2, 30, 0, 300))
        assertEquals(60, ScrollMath.keepInView(12, 30, 0, 300).let { 60 }.let { ScrollMath.keepInView(2, 30, 90, 300) })
        assertEquals(90, ScrollMath.keepInView(12, 30, 0, 300))   // bottom = 390, view 300 => 90
        assertEquals(50 * 30 - 300 + 30, ScrollMath.keepInView(50, 30, 0, 300))
        assertEquals(17, ScrollMath.keepInView(5, 30, 17, 0))
    }

    @Test fun foldRangesByIndentPython() {
        val lines = "def f():\n    a = 1\n    if a:\n        b = 2\n\nx = 3".lines()
        val r = FoldRanges.byIndent(lines)
        assertTrue(r.contains(FoldRange(0, 3))); assertTrue(r.contains(FoldRange(2, 3)))
        assertFalse(r.any { it.startLine == 5 })
    }

    @Test fun foldRangesByBracesEndsBeforeClosingLine() {
        val r = FoldRanges.byBraces("fun f() {\n  a()\n  b()\n}\nval x = 1".lines())
        assertEquals(listOf(FoldRange(0, 2)), r)
    }

    @Test fun statusLineShowsThemeOnce() {
        val t = StatusLine.text("Python", "Ln 1, Col 1", "", 0, false, false, false, null, "darcula")
        assertEquals(1, Regex("darcula").findAll(t).count())
        assertTrue(t.startsWith("Python   Ln 1, Col 1   darcula   Ctrl+P"))
    }

    @Test fun statusLineNamesATruncatedTab() {
        val t = StatusLine.text("Plain text", "Ln 1, Col 1", "", 0, false, true, true, null, "darcula", hint = false,
            trunc = "read-only, first 2 of 13 MB")
        assertTrue(t.startsWith("Plain text   Ln 1, Col 1   read-only, first 2 of 13 MB   darcula"))
        assertFalse(t.contains("light mode"))
        assertEquals(1, Regex("read-only").findAll(t).count())
    }

    @Test fun compactStatusLineNamesATruncatedTab() {
        assertEquals("Plain text  Ln 1, Col 1  read-only, first 2 of 13 MB",
            StatusLine.compact("", "", 0, false, true, null, trunc = "read-only, first 2 of 13 MB"))
    }

    @Test fun statusLineOptionalParts() {
        val t = StatusLine.text("Go", "Ln 2, Col 3", "main > f", 2, true, true, false, "UTF-8", "ayu-dark", hint = false)
        assertEquals("Go   Ln 2, Col 3   main > f   2 problems   remote   read-only   UTF-8   ayu-dark   ", t)
    }
}
