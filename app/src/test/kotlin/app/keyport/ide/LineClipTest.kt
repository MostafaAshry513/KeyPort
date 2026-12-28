package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * COPYING AND CUTTING A LINE WHEN NOTHING IS SELECTED - the state these keys are in on a phone, where selecting one line by
 * hand is the awkward gesture the app exists to avoid.
 *
 * The subtle half is the newline: a line copied without it joins whatever it is pasted next to, and a line cut without it
 * leaves an empty line behind. Both are pinned here, including the two ends of the file.
 */
class LineClipTest {
    @Test fun aLineIsCopiedWithTheNewlineThatEndsIt() {
        assertEquals("abc\n", LineClip.lineText("abc", isLastLine = false))
        // An empty line in the middle of a file is just its newline, and that is what "copy this line" copies.
        assertEquals("\n", LineClip.lineText("", isLastLine = false))
    }

    @Test fun theLastLineHasNoNewlineToTake() {
        assertEquals("abc", LineClip.lineText("abc", isLastLine = true))
        assertEquals("", LineClip.lineText("", isLastLine = true))
    }

    @Test fun aCutInTheMiddleTakesTheLineAndItsNewline() {
        assertEquals(LineClip.Del(3, 0, 4, 0), LineClip.deleteSpan(line = 3, lineCount = 9, lineLen = 12, prevLen = 5))
    }

    @Test fun aCutOfTheLastLineTakesTheNewlineBeforeItInstead() {
        // Deleting the previous line's newline is what leaves no empty line where the last line was.
        assertEquals(LineClip.Del(7, 5, 8, 11), LineClip.deleteSpan(line = 8, lineCount = 9, lineLen = 11, prevLen = 5))
    }

    @Test fun aFileWithOneLineIsCutFromItsOwnText() {
        assertEquals(LineClip.Del(0, 0, 0, 4), LineClip.deleteSpan(line = 0, lineCount = 1, lineLen = 4, prevLen = 0))
        // ... and an empty single line has nothing to cut at all: the line IS the newline that would go.
        assertNull(LineClip.deleteSpan(line = 0, lineCount = 1, lineLen = 0, prevLen = 0))
    }

    /**
     * THE WIRING, READ FROM THE SOURCE: the keys must route through the line path when there is no selection, and the
     * palette must offer it by name and by id. A helper nothing calls would leave Ctrl+C as dead on a phone as it was.
     */
    @Test fun theKeysAndThePaletteRouteThroughTheLinePath() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Copy\", id = \"edit.copy\", \"Ctrl\\+C\"\\) \\{ copyLineOrSelection\\(\\) }").containsMatchIn(act))
        assertTrue(Regex("Cmd\\(\"Edit: Cut\", id = \"edit.cut\", \"Ctrl\\+X\"\\) \\{ cutLineOrSelection\\(\\) }").containsMatchIn(act))
        assertTrue(Regex("Cmd\\(\"Edit: Copy Line\", \"\"\\) \\{ copyLineOrSelection\\(\\) }").containsMatchIn(act))
        assertTrue(Regex("Cmd\\(\"Edit: Cut Line\", \"\"\\) \\{ cutLineOrSelection\\(\\) }").containsMatchIn(act))
        assertTrue(act.contains("\"edit.copyLine\" to { copyLineOrSelection() }"))
        assertTrue(act.contains("\"edit.cutLine\" to { cutLineOrSelection() }"))
        assertTrue(
            "a selection keeps the old behaviour",
            Regex("private fun copyLineOrSelection\\(\\) \\{[\\s\\S]{0,300}?if \\(ed\\.cursor\\.isSelected\\) \\{ ed\\.copyText\\(\\); return }").containsMatchIn(act),
        )
        assertTrue(
            "a cut is one undo step",
            Regex("private fun cutLineOrSelection\\(\\) \\{[\\s\\S]{0,1200}?beginBatchEdit\\(\\)[\\s\\S]{0,400}?endBatchEdit\\(\\)").containsMatchIn(act),
        )
    }
}
