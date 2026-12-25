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

    @Test fun statusLineShowsAMessageInsteadOfTheHint() {
        val msg = "Deleted. 1 open tab(s) keep their unsaved text; save as to keep them."
        val t = StatusLine.text("Python", "Ln 1, Col 1", "", 0, false, false, false, null, "darcula", message = msg)
        assertTrue(t.endsWith(msg))
        assertFalse(t.contains(StatusLine.HINT))
    }

    @Test fun statusLineKeepsTheHintWithoutAMessage() {
        val t = StatusLine.text("Python", "Ln 1, Col 1", "", 0, false, false, false, null, "darcula")
        assertTrue(t.endsWith(StatusLine.HINT))
    }

    /**
     * THE SQUEEZED LINE CARRIES THE OUTLINE POSITION, AND NOTHING ELSE MOVES. Both halves are asserted because either
     * alone would let the defect back in: a crumb that appears while the cursor or the message drops is a trade, not a
     * fix, and a line that keeps everything but the crumb is the state this was written for.
     */
    @Test fun compactStatusLineCarriesTheCrumbWithoutLosingItsOtherFields() {
        val t = StatusLine.compact("Markdown", "Ln 7, Col 1", 2, true, false, "UTF-8", "saved", crumbs = "Alpha > Beta")
        assertTrue("the squeezed line lost the crumb: <$t>", t.contains("Alpha > Beta"))
        assertTrue("the cursor vanished: <$t>", t.contains("Ln 7, Col 1"))
        assertTrue("the encoding vanished: <$t>", t.contains("UTF-8"))
        assertTrue("the message vanished: <$t>", t.contains("saved"))
        assertTrue("the problems count vanished: <$t>", t.contains("2 problems"))
        assertTrue("the remote flag vanished: <$t>", t.contains("remote"))
        assertTrue("the crumb is drawn before the cursor: <$t>", t.indexOf("Alpha > Beta") > t.indexOf("Ln 7, Col 1"))
    }

    @Test fun compactStatusLineWithoutACrumbIsUnchanged() {
        assertEquals(
            StatusLine.compact("Python", "Ln 1, Col 1", 0, false, false, null, "m"),
            StatusLine.compact("Python", "Ln 1, Col 1", 0, false, false, null, "m", crumbs = ""),
        )
    }

    /** The crumb the squeezed line gets is shortened by the label's own rule, not by a budget invented for the status line. */
    @Test fun aLongCrumbIsElidedByTheLabelsOwnCap() {
        val syms = (1..8).map { Symbol("Section number $it", "heading", it, it) }
        val label = Breadcrumb.label(syms, 8, max = 28)
        assertTrue("the label is longer than its cap: <$label> (${label.length})", label.length <= 28)
        assertTrue("the label is not elided from the front: <$label>", label.startsWith("..."))
    }

    @Test fun compactStatusLineShowsTheMessage() {
        val msg = "Deleted. 1 open tab(s) keep their unsaved text; save as to keep them."
        val t = StatusLine.compact("Python", "Ln 1, Col 1", 0, false, false, null, msg)
        assertTrue(t.contains(msg))
    }

    /**
     * The empty-result messages that moved from a toast to the status line (29 sites, three of which are the same
     * "not in a git repo" and share one helper). The wording is the user-facing text, so it has to survive both
     * line shapes verbatim: a truncating or filtering line would silently lose the only record of what happened.
     */
    @Test fun statusLineKeepsEveryConvertedMessageVerbatim() {
        val msgs = listOf(
            "No block to fold here", "Nothing folded on this line", "No enclosing block",
            "No runner for main.py. Add a task in tasks.json", "Not debugging. Ctrl+F5 starts pdb",
            "Nothing to rerun yet", "No file:line locations in the terminal output",
            "No room is open - pair devices first", "No devices linked. Room code: 123456",
            "No split. Ctrl+\\ splits the editor", "No enclosing brackets", "No matching bracket",
            "No symbols found", "No definition found", "No references", "No symbols",
            "Nothing to format (or no formatter)", "No branches (not a git repo?)", "Not in a git repo",
            "No commits (not a git repo?)", "No changes vs HEAD",
            "No matches (3 files skipped: binary, huge or unreadable)", "Nothing selected",
            "Nothing to undo", "No recent files", "No recent folders",
        )
        for (m in msgs) {
            val t = StatusLine.text("Python", "Ln 1, Col 1", "", 0, false, false, false, null, "darcula", message = m)
            assertTrue("text lost <$m>: <$t>", t.contains(m))
            val c = StatusLine.compact("Python", "Ln 1, Col 1", 0, false, false, null, m)
            assertTrue("compact lost <$m>: <$c>", c.contains(m))
        }
    }

    @Test fun debugKeysReadThePausedLineFromPdbsOwnFrame() {
        // The shapes pdb actually prints, including the ones that are not a frame.
        assertEquals(12, DebugKeys.pausedLine(listOf("Breakpoint 1 at /home/qa/dbg.py:5", "> /home/qa/dbg.py(12)f()", "(Pdb) ")))
        assertEquals(3, DebugKeys.pausedLine(listOf("> /home/qa/dbg.py(1)f()", "-> def f():", "> /home/qa/dbg.py(3)f()", "(Pdb) ")))
        assertEquals(null, DebugKeys.pausedLine(listOf("(Pdb) ", "The program finished and will be restarted")))
        assertEquals(null, DebugKeys.pausedLine(emptyList()))
        // A path with spaces or parentheses in it must not confuse the line number.
        assertEquals(7, DebugKeys.pausedLine(listOf("> /home/qa/my (old) dir/x.py(7)<module>()")))
        // And the line a row reads is the one the user sees.
        assertEquals("op=debug result=paused line=12", LspOutcome.debug(12))
    }

    private val pyDoc = "def greet(name):\n    return name\n\nx = 1\n    greet(\"again\")\n"

    @Test fun lspOutcomeWordSaysWhenTheCaretIsNotOnAnIdentifier() {
        // The shape that made two device rows unreadable: the caret parked on the indent, where the server is right
        // to answer nothing. The word is what tells a row which of the two it was.
        assertEquals("", LspOutcome.wordAt(pyDoc, 4, 0))
        assertEquals("", LspOutcome.wordAt(pyDoc, 4, 3))
        assertEquals("greet", LspOutcome.wordAt(pyDoc, 4, 4))
        assertEquals("greet", LspOutcome.wordAt(pyDoc, 4, 8))
        assertEquals("greet", LspOutcome.wordAt(pyDoc, 4, 9)) // caret just past the word, on the '('
        assertEquals("greet", LspOutcome.wordAt(pyDoc, 0, 4))
        assertEquals("return", LspOutcome.wordAt(pyDoc, 1, 4))
        assertEquals("x", LspOutcome.wordAt(pyDoc, 3, 0))
        assertEquals("", LspOutcome.wordAt(pyDoc, 2, 0)) // blank line
        assertEquals("", LspOutcome.wordAt(pyDoc, 9, 0)) // past the last line
    }

    @Test fun lspOutcomeStatusLineNamesTheSite() {
        // A row asserts which command answered, not the wording: the id is the stable half of the record.
        assertEquals("op=status result=said id=fold.none detail=No block to fold here",
            LspOutcome.status("fold.none", "No block to fold here"))
        val one = LspOutcome.status("lsp.norefs", "No references\nsecond line")
        assertEquals(1, one.lines().size)
        assertTrue(one.endsWith("detail=No references second line"))
    }

    @Test fun lspOutcomeSaveLineNamesWhatItWrote() {
        // PY4C could not be attributed because the save path said nothing at all: a lost Ctrl+S and a save that
        // wrote the pre-edit text were both silence. The line carries the bytes and the hash of the text being
        // written, in a fixed order, so a row can compare it with the buffer's own hash.
        assertEquals("op=save result=begin file=pylsp.py bytes=236 hash=-123 uri=file:///a.py",
            LspOutcome.save("begin", "pylsp.py", "file:///a.py", 236, -123))
        assertEquals("op=save result=ok file=pylsp.py bytes=230 hash=45 uri=file:///a.py",
            LspOutcome.save("ok", "pylsp.py", "file:///a.py", 230, 45))
        assertTrue(LspOutcome.save("refused", "pylsp.py", "file:///a.py", 1, 2).startsWith("op=save result=refused file=pylsp.py bytes=1 hash=2 uri="))
    }

    @Test fun lspOutcomeLineHasOneStableShape() {
        assertEquals("op=def result=empty caret0=7:0 word=- uri=file:///a.py",
            LspOutcome.line("def", "empty", 7, 0, "file:///a.py"))
        assertEquals("op=refs result=ok caret0=7:4 word=greet uri=file:///a.py detail=n=3",
            LspOutcome.line("refs", "ok", 7, 4, "file:///a.py", word = "greet", detail = "n=3"))
        // A detail carrying a newline must not split the record in two: the second half would be invisible to a grep.
        val one = LspOutcome.line("format", "error", 1, 2, "file:///a.py", null, "line one\nline two")
        assertEquals(1, one.lines().size)
        assertTrue(one.endsWith("detail=line one line two"))
        // Keys in a fixed order whatever the values are, so a row can match on the prefix.
        assertTrue(LspOutcome.line("hover", "ok", 0, 0, "file:///b.py", "x").startsWith("op=hover result=ok caret0=0:0 word=x uri=file:///b.py"))
    }

    @Test fun ctrlFOnAnOpenBarSelectsTheQuerySoTheNextTypingReplacesIt() {
        val f = FindField(); f.open(); f.type('l')
        assertFalse(f.fresh)
        f.selectAll()
        assertTrue(f.fresh)
        "line".forEach { f.type(it) }
        assertEquals("line", f.text)
        val e = FindField(); e.selectAll(); assertFalse(e.fresh)   // an empty query has nothing to select
    }

    @Test fun refusalLineIsWrittenOncePerVisitAndStaysOneLine() {
        // R01B-REFUSED asserts the truncation is announced once per visit, and the announcement is a toast, which no
        // uiautomator dump carries: on run 48261630647 that row counted zero announcement nodes in all four dumps. The
        // count therefore comes from this line - present on the first swallowed keystroke, absent on every one after
        // it in the same visit - so a build that speaks on every key reds here and on the row.
        assertEquals("op=refuse result=announced file=big12.txt caret0=3:7 detail=file is 14 MB, showing the first 1 MB read-only",
            LspOutcome.refuse(false, "big12.txt", 3, 7, "file is 14 MB, showing the first 1 MB read-only"))
        assertNull(LspOutcome.refuse(true, "big12.txt", 3, 7, "file is 14 MB, showing the first 1 MB read-only"))
        // A note carrying a newline must not split the record in two: the second half would be invisible to a grep.
        val one = LspOutcome.refuse(false, "big12.txt", 0, 0, "note\nsecond line")
        assertNotNull(one)
        assertEquals(1, one!!.lines().size)
        assertTrue(one.endsWith("detail=note second line"))
    }
}
