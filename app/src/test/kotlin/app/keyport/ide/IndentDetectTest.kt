package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A FILE'S OWN INDENTATION, read from the file rather than assumed from the settings.
 *
 * The cases that matter are the ones where the obvious rule is wrong: the minimum indent is not the unit when one line is
 * aligned, a tab-led line in a space-indented file must not turn the whole answer into tabs, and a file whose lines
 * disagree has no answer at all - [IndentDetect.detect] returns null there, because a silent default would be applied to
 * every file the editor touches.
 */
class IndentDetectTest {
    @Test fun twoSpaceJavaScriptReadsAsTwo() {
        val g = IndentDetect.detect("function f() {\n  if (a) {\n    return 1\n  }\n}\n")
        assertEquals(IndentDetect.Guess(tabs = false, width = 2), g)
        assertEquals("  ", g!!.unit)
    }

    @Test fun fourSpaceCodeReadsAsFour() {
        assertEquals(IndentDetect.Guess(tabs = false, width = 4), IndentDetect.detect("fun f() {\n    if (a) {\n        b()\n    }\n}\n"))
    }

    @Test fun anAlignedContinuationDoesNotBecomeTheUnit() {
        // The second line is aligned under the call's argument at 6; the file's step is still 4, and only the common
        // divisor of every level says so - the minimum alone would answer 6.
        val text = "fun f() {\n    call(\n      a,\n    )\n}\n"
        assertEquals(IndentDetect.Guess(tabs = false, width = 4), IndentDetect.detect(text))
    }

    @Test fun tabIndentedFileReadsAsTabs() {
        val g = IndentDetect.detect("key:\n\tvalue:\n\t\tdeep\n")
        assertEquals(IndentDetect.Guess(tabs = true, width = 1), g)
        assertEquals("\t", g!!.unit)
    }

    @Test fun oneSpaceArtifactInASpaceFileDoesNotWin() {
        // A single line pasted at column 1 makes the divisor 1; the most common indent is then the answer, and it has to
        // be a unit rather than the artifact.
        val text = "a\n b\n    c\n    d\n        e\n"
        assertEquals(IndentDetect.Guess(tabs = false, width = 4), IndentDetect.detect(text))
    }

    @Test fun aFileWithNoIndentationHasNoAnswer() {
        assertNull(IndentDetect.detect(""))
        assertNull(IndentDetect.detect("a\nb\nc\n"))
        assertNull(IndentDetect.detect("  \n\t\n"))       // blank lines carry no information
    }

    @Test fun aFileWhoseLinesDisagreeHasNoAnswer() {
        // 2, 5 and 9 share no unit and no indent occurs twice: nothing here can be called the file's step.
        assertNull(IndentDetect.detect("a\n  b\n     c\n         d\n"))
    }

    @Test fun tabsOutnumberingSpacesWin() {
        assertEquals(IndentDetect.Guess(tabs = true, width = 1), IndentDetect.detect("a\n\tb\n\tc\n  d\n"))
    }

    @Test fun theUnitIsTheStringTheTabKeyWouldType() {
        // IndentStyle is what Tab reads, so a guess has to be expressible through it: the same width and the same choice
        // of character spells the same unit.
        val g = IndentDetect.detect("{\n  \"a\": 1\n}\n")!!
        assertEquals(" ".repeat(g.width), g.unit)
        assertTrue(g.unit != "\t")
    }

    /**
     * THE WIRING IS PART OF THE FEATURE and is checked the way the palette's other entries are: from the source, because
     * the command itself lives inside MainActivity and a JVM test cannot tap a palette row. Without the second half the
     * detection would be a function nobody can reach, which is the shape of the F17 gaps this project keeps finding.
     */
    @Test fun thePaletteEntryAndTheRouterIdCallItAndItPersists() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(
            "the palette exposes the command and wires it to detectIndentation",
            Regex("Cmd\\(\"Edit: Detect Indentation From This File\", \"\"\\) \\{ detectIndentation\\(\\) }").containsMatchIn(src),
        )
        assertTrue(
            "the command is bindable by id as edit.detectIndent",
            Regex("\"edit\\.detectIndent\" to \\{ detectIndentation\\(\\) }").containsMatchIn(src),
        )
        assertTrue(
            "the adopted indent goes through changeSettings, so Tab, the panel and settings.json agree",
            Regex("private fun detectIndentation\\(\\) \\{[\\s\\S]{0,2000}?changeSettings \\{").containsMatchIn(src),
        )
    }
}
