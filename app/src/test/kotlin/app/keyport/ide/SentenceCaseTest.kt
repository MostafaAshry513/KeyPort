package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: TRANSFORM TO SENTENCE CASE - the first letter of every sentence goes up, everything else goes down, a newline
 * starts a sentence, and the abbreviations it cannot know about are named in the object's own documentation.
 */
class SentenceCaseTest {
    @Test fun theFirstLetterGoesUpAndTheRestGoDown() {
        assertEquals("Hello world", SentenceCase.of("HELLO WORLD"))
        assertEquals("The quick brown fox", SentenceCase.of("the QUICK brown FOX"))
    }

    @Test fun everySentenceStartsAgain() {
        assertEquals("One. Two! Three?", SentenceCase.of("one. two! three?"))
        assertEquals("Hello.  World", SentenceCase.of("hello.  world"))
        assertEquals("A. B. C", SentenceCase.of("a. b. c"))
    }

    @Test fun aNewlineStartsASentence() {
        assertEquals("First line\nSecond line", SentenceCase.of("first line\nsecond line"))
        assertEquals("A\n\nB", SentenceCase.of("a\n\nb"))
    }

    @Test fun theWhitespaceAndPunctuationAreLeftAlone() {
        assertEquals("  Hello  ", SentenceCase.of("  HELLO  "))
        assertEquals("Hello, world.", SentenceCase.of("HELLO, WORLD."))
        assertEquals("1 apple", SentenceCase.of("1 APPLE"))
    }

    @Test fun anAbbreviationIsNotGuessedAt() {
        assertEquals("E.G. This", SentenceCase.of("e.g. THIS"))
        assertEquals("Dr. Smith", SentenceCase.of("dr. smith"))
    }

    @Test fun nothingToChangeIsRefused() {
        assertNull(SentenceCase.of(""))
        assertNull("already in sentence case", SentenceCase.of("Hello world. Two."))
        assertNull(SentenceCase.of("\n\n"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Transform to Sentence Case\", \"\") { transformSentenceCase() }"))
        assertTrue(act.contains("\"edit.toSentence\" to { transformSentenceCase() }"))
        val helper = Regex("private fun transformSentenceCase\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("SentenceCase.of("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to change is said out loud", helper.contains("already in sentence case"))
    }
}
