package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COUNT WORDS AND CHARACTERS - words as runs of non-whitespace, characters as code points (so an emoji is one),
 * lines without inventing an extra empty line from a trailing newline, and the singular/plural sentence the status line
 * shows.
 */
class TextStatsTest {
    @Test fun wordsAreRunsOfNonWhitespace() {
        assertEquals(3, TextStats.of("one two three").words)
        assertEquals("punctuation does not split a word", 3, TextStats.of("don't 42 well-known").words)
        assertEquals(0, TextStats.of("   \n\t ").words)
    }

    @Test fun charactersAreCodePointsNotUtf16Units() {
        assertEquals(1, TextStats.of("\uD83D\uDE00").chars)
        assertEquals(2, TextStats.of("a\uD83D\uDE00").chars)
        assertEquals(2, TextStats.of("a b").charsNoSpaces)
    }

    @Test fun linesDoNotGrowFromATrailingNewline() {
        assertEquals(1, TextStats.of("a").lines)
        assertEquals(2, TextStats.of("a\nb").lines)
        assertEquals("a trailing newline is not an extra empty line", 2, TextStats.of("a\nb\n").lines)
        assertEquals(0, TextStats.of("").lines)
    }

    @Test fun theSentenceUsesSingulars() {
        assertEquals("1 word, 2 chars, 1 line", TextStats.sentence(TextStats.of("ab")))
        assertEquals("3 words, 5 chars, 2 lines", TextStats.sentence(TextStats.of("a b\nc")))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Count Words and Characters\", \"\") { countTextStats() }"))
        assertTrue(act.contains("\"edit.countStats\" to { countTextStats() }"))
        val helper = Regex("private fun countTextStats\\(\\) \\{([\\s\\S]{0,800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val text = if (c.isSelected) ed.text.substring(c.left, c.right) else ed.text.toString()"))
        assertTrue(helper.contains("TextStats.of(text)"))
        assertTrue(helper.contains("TextStats.sentence(s)"))
        assertTrue(helper.contains("\" in the selection\""))
    }
}
