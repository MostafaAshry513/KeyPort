package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE CLIPBOARD HISTORY: what it remembers, in what order, and what a row may say.
 *
 * The behaviour that matters on a phone is that the item before last is still there - the clipboard itself holds one thing.
 * The rules that keep it honest are the rest: duplicates move forward instead of filling the list, blank text is not an item,
 * the cap is the cap, and a preview is one line whatever was copied.
 */
class ClipRingTest {
    @Test fun theMostRecentItemComesFirst() {
        val r = ClipRing(8)
        r.add("first"); r.add("second")
        assertEquals(listOf("second", "first"), r.items())
    }

    @Test fun copyingTheSameTextAgainMovesItForwardInsteadOfDuplicatingIt() {
        val r = ClipRing(8)
        r.add("a"); r.add("b"); r.add("a")
        assertEquals(listOf("a", "b"), r.items())
    }

    @Test fun blankTextIsNotAnItem() {
        val r = ClipRing(8)
        assertFalse(r.add(""))
        assertFalse(r.add("   \n\t"))
        assertTrue(r.isEmpty())
        r.add("x")
        assertTrue(r.items().contains("x"))
    }

    @Test fun theCapDropsTheOldest() {
        val r = ClipRing(3)
        listOf("a", "b", "c", "d").forEach { r.add(it) }
        assertEquals(listOf("d", "c", "b"), r.items())
    }

    @Test fun aPreviewIsOneLineWithTheLinesItStillHas() {
        assertEquals("alpha", ClipRing.label("alpha"))
        assertEquals("alpha  (+2 lines)", ClipRing.label("alpha\nbeta\ngamma"))
        assertEquals("alpha  (+1 line)", ClipRing.label("alpha\nbeta"))
        // Tabs do not stretch a row out, and trailing spaces are not part of what the item is.
        assertEquals("a b", ClipRing.label("a\tb"))
        assertEquals("alpha", ClipRing.label("  alpha  "))
        // A very long first line is elided rather than wrapped.
        val long = ClipRing.label("x".repeat(200))
        assertTrue("elided: $long", long.length <= ClipRing.LABEL_MAX)
        assertTrue(long.endsWith("\u2026"))
    }

    /**
     * THE WIRING, READ FROM THE SOURCE: a ring nothing fills, or a history no command opens, is the F17 shape of a feature
     * that exists and changes nothing. Copy, paste, the palette row, its id and the list it opens all have to be there.
     */
    @Test fun copyPasteAndThePaletteAllReachIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("copying remembers the text", Regex("cm\\.setPrimaryClip\\(android\\.content\\.ClipData\\.newPlainText\\(\"KeyPort\", t\\)\\)\\s*\\n\\s*clipRing\\.add\\(t\\)").containsMatchIn(act))
        assertTrue("pasting remembers it too", Regex("private fun pasteIntoEditor\\(text: String\\) \\{\\s*if \\(text\\.isEmpty\\(\\)\\) return[\\s\\S]{0,1600}?clipRing\\.add\\(text\\)").containsMatchIn(act))
        assertTrue(Regex("Cmd\\(\"Edit: Paste from Clipboard History\", \"\"\\) \\{ pasteHistory\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.pasteHistory\" to { pasteHistory() }"))
        assertTrue("the system clipboard is read when the history opens", Regex("private fun pasteHistory\\(\\) \\{[\\s\\S]{0,1600}?clipRing\\.add\\(clipboardText\\(\\)\\)").containsMatchIn(act))
        assertTrue("the rows paste the item they name", Regex("PRow\\(ClipRing\\.label\\(t\\)\\) \\{ pasteIntoEditor\\(t\\) }").containsMatchIn(act))
    }
}
