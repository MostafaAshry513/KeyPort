package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * WHOLE WORD, as the pattern the engine is actually given.
 *
 * Neither Sora's searcher nor [FindIndex] has a whole-word switch - they take a pattern and a "is it a regex" flag - so
 * asking for whole word means wrapping the query in word boundaries and moving the engine into regex mode. These tests pin
 * that translation, and the case where the answer is "leave the user's expression alone".
 */
class FindPatternTest {
    @Test fun wholeWordOffHandsTheQueryThroughUnchanged() {
        assertEquals(FindPattern.Built("foo", false), FindPattern.build("foo", false, false))
        assertEquals(FindPattern.Built("fo+", true), FindPattern.build("fo+", true, false))
    }

    @Test fun wholeWordOnWrapsTheQueryAndSaysItIsARegex() {
        val b = FindPattern.build("foo", false, true)
        assertTrue("the caller has to put the engine in regex mode", b.regex)
        assertEquals("\\b\\Qfoo\\E\\b", b.pattern)
    }

    @Test fun theQuerysOwnRegexCharactersStayLiteral() {
        // A dot is a dot: whole word must not turn "a.b" into "any character".
        assertEquals("\\b\\Qa.b\\E\\b", FindPattern.build("a.b", false, true).pattern)
        assertEquals("\\b\\Q(paren)\\E\\b", FindPattern.build("(paren)", false, true).pattern)
    }

    @Test fun inRegexModeTheToggleIsIgnoredRatherThanRewritingTheExpression() {
        // Wrapping someone's regex in \b changes what they wrote; the flag row says which flags are on instead.
        assertEquals(FindPattern.Built("a|b", true), FindPattern.build("a|b", true, true))
    }

    @Test fun anEmptyQueryIsNeverAWrappedEmptyPattern() {
        assertEquals(FindPattern.Built("", false), FindPattern.build("", false, true))
    }

    @Test fun theEngineHonoursTheBoundariesThePatternAsksFor() {
        // End to end through the real matcher: "foo" inside "barfoo" is not a hit, the word at the start is.
        val b = FindPattern.build("foo", false, true)
        val r = FindIndex.firstAtOrAfter("foo barfoo", b.pattern, b.regex, false, 0)!!
        assertEquals(0, r.start)
        assertEquals(1, r.count)
        // And a plain search still finds both, so the difference is the boundary and not the engine.
        assertEquals(2, FindIndex.firstAtOrAfter("foo barfoo", "foo", false, false, 0)!!.count)
    }

    @Test fun theFilesSearchUsesTheSameRule() {
        val o = SearchOpts(regex = false, caseSensitive = true, wholeWord = true)
        val re = ProjectReplace.compile("foo", o)
        assertTrue(re.containsMatchIn("foo bar"))
        assertFalse(re.containsMatchIn("barfoo"))
        // Regex mode with the flag on is still the user's expression.
        val re2 = ProjectReplace.compile("fo+", SearchOpts(regex = true, caseSensitive = true, wholeWord = true))
        assertTrue(re2.containsMatchIn("barfoo"))
    }

    /**
     * THE TOGGLES AND THE WIRING, read from the source: a flag no key reaches, or a find bar that does not show which
     * search it is running, would be a feature that exists on paper only.
     */
    @Test fun theToggleReachesBothSearchesAndTheBarShowsIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("the find bar's key toggles it", Regex("KEYCODE_W\\) \\{ wholeWord = !wholeWord; runSearch\\(false\\)").containsMatchIn(act))
        assertTrue("the palette search row toggles it", Regex("KEYCODE_W -> if \\(event.isAltPressed && searchFlagsApply\\(\\)\\) \\{ wholeWord = !wholeWord").containsMatchIn(act))
        assertTrue("the editor's search is handed the built pattern", Regex("ed\\.searcher\\.search\\(p\\.pattern, opts\\)").containsMatchIn(act))
        assertTrue("the jump's index is handed the same pattern", Regex("FindIndex\\.firstAtOrAfter\\(ed\\.text\\.toString\\(\\), p\\.pattern, p\\.regex").containsMatchIn(act))
        assertTrue("the in-files search carries the flag", Regex("SearchOpts\\(useRegex, caseSens, wholeWord\\)").containsMatchIn(act))
        assertTrue("grep gets -w", act.contains("if (wholeWord && !useRegex) \" -w\" else \"\""))
        assertTrue("the bar renders the flag", Regex("FindBarView\\(findText, !inReplField, findInfo, caseSens, useRegex, wholeWord,").containsMatchIn(act))
        assertTrue("the palette says which chords exist", act.contains("Alt+W word"))
    }
}
