package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Where a snippet's tab stops land once the popup has inserted its body.
 *
 * The item replaces the typed prefix with the expanded body at (line, column - prefixLength), and SnippetEngine hands the
 * stops back relative to the body. Every one of them has to move by the body's start before the editor can select it, and
 * a stop one character out selects the wrong text - which on a device looks like the popup misbehaving rather than like
 * arithmetic. This is that arithmetic, tested without an editor.
 */
class SnippetStopPlacementTest {

    private val funBody = "fun \${1:name}(\${2:args}): \${3:Unit} {"

    @Test fun everyStopMovesByTheBodysStart() {
        val ex = SnippetEngine.expand(funBody)
        val base = 120
        val placed = SnippetEngine.placeStops(ex, base)
        assertEquals("no stop is added or lost", ex.tabStops.size, placed.size)
        ex.tabStops.forEachIndexed { i, s ->
            assertEquals("start of stop ${s.index}", base + s.start, placed[i].start)
            assertEquals("end of stop ${s.index}", base + s.end, placed[i].end)
        }
    }

    @Test fun theFirstStopSelectsTheFirstPlaceholder() {
        val ex = SnippetEngine.expand(funBody)
        val placed = SnippetEngine.placeStops(ex, 40)
        val first = placed.first()
        val text = "x".repeat(40) + ex.text
        assertEquals("the first stop selects the default of \${1}", "name", text.substring(first.start, first.end))
    }

    @Test fun theLastStopIsTheImplicitEndOfTheBody() {
        val ex = SnippetEngine.expand(funBody)
        val placed = SnippetEngine.placeStops(ex, 7)
        val last = placed.last()
        assertEquals("the last stop is \$0", 0, last.index)
        assertEquals("and it sits at the end of the inserted body", 7 + ex.text.length, last.start)
    }

    @Test fun aBodyWithNoPlaceholdersStillHasTheEndStop() {
        val ex = SnippetEngine.expand("package com.example")
        val placed = SnippetEngine.placeStops(ex, 3)
        assertTrue("there is always somewhere for the caret to end", placed.isNotEmpty())
        assertEquals(3 + ex.text.length, placed.last().start)
    }
}
