package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE: COPY THE FILE'S STATISTICS - the bytes are the caller's number, the counts come from the buffer, the size is
 * human and the counts are grouped, and a trailing newline does not invent a line.
 */
class FileStatsTest {
    @Test fun theSentenceCarriesSizeLinesWordsAndCharacters() {
        assertEquals("12 B · 2 lines · 4 words · 8 characters", FileStats.line(12, "a b\nc d\n"))
        assertEquals("5 B · 1 line · 1 word · 3 characters", FileStats.line(5, "abc"))
    }

    @Test fun aTrailingNewlineDoesNotInventALine() {
        assertEquals("1 line", FileStats.line(0, "a\n").split(" · ")[1])
        assertEquals("2 lines", FileStats.line(0, "a\nb").split(" · ")[1])
        assertEquals("2 lines", FileStats.line(0, "a\nb\n").split(" · ")[1])
        assertEquals("0 lines", FileStats.line(0, "").split(" · ")[1])
    }

    @Test fun theSizeIsHuman() {
        assertEquals("0 B", FileStats.human(0))
        assertEquals("999 B", FileStats.human(999))
        assertEquals("1.0 KB", FileStats.human(1000))
        assertEquals("1.2 KB", FileStats.human(1234))
        assertEquals("the rule is one decimal below 10 and none above", "12 KB", FileStats.human(12345))
        assertEquals("123 KB", FileStats.human(123456))
        assertEquals("1.2 MB", FileStats.human(1_234_567))
        assertEquals("3.0 GB", FileStats.human(3_000_000_000L))
        assertEquals("a negative size is not a size", "0 B", FileStats.human(-5))
    }

    @Test fun theCountsAreGrouped() {
        assertEquals("0", FileStats.group(0))
        assertEquals("999", FileStats.group(999))
        assertEquals("1,000", FileStats.group(1000))
        assertEquals("1,234,567", FileStats.group(1_234_567))
    }

    @Test fun oneOfSomethingIsSingular() {
        assertEquals("1 line", FileStats.line(0, "a").split(" · ")[1])
        assertEquals("1 word", FileStats.line(0, "a").split(" · ")[2])
        assertEquals("1 character", FileStats.line(0, "a").split(" · ")[3])
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Copy the File's Statistics\", id = \"file.copyStats\", \"\") { copyFileStatistics() }"))
        assertTrue(act.contains("\"file.copyStats\" to { copyFileStatistics() }"))
        val helper = Regex("private fun copyFileStatistics\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("FileStats.line("))
        assertTrue("the clipboard is written", helper.contains("setClipboard("))
        assertTrue("a tab with no file is refused", helper.contains("No file"))
    }
}
