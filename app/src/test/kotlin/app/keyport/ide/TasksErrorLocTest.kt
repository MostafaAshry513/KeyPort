package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A compiler message can name a file in Arabic, and that path has to become a file:line link.
 *
 * The pattern was written with `\w`, which is ASCII in Java unless UNICODE_CHARACTER_CLASS is set, so
 * `تقرير.py:12:5` produced no link at all, and a mixed path like `/home/u/مشروع/build.gradle.kts:7:1`
 * produced a link to `/build.gradle.kts`: the tail after the last non-ASCII character, which is worse
 * than no link because it looks like it worked and opens the wrong file.
 */
class TasksErrorLocTest {

    private fun locs(text: String) = Tasks.errorLocations(listOf(text)).map { "${it.path}:${it.line}:${it.col}" }

    @Test
    fun aPathWithArabicFoldersAndFileNameBecomesALink() {
        assertEquals(
            listOf("/home/u/\u0645\u0634\u0631\u0648\u0639/\u062a\u0642\u0631\u064a\u0631.py:12:5"),
            locs("/home/u/\u0645\u0634\u0631\u0648\u0639/\u062a\u0642\u0631\u064a\u0631.py:12:5: SyntaxError: bad"),
        )
    }

    @Test
    fun aRelativeArabicFileNameBecomesALink() {
        assertEquals(listOf("\u062a\u0642\u0631\u064a\u0631.py:12:5"), locs("\u062a\u0642\u0631\u064a\u0631.py:12:5: error"))
    }

    @Test
    fun theTypeScriptParenthesisFormWorksInArabicToo() {
        assertEquals(listOf("\u0645\u0644\u0641.ts:10:4"), locs("\u0645\u0644\u0641.ts(10,4): error TS1005"))
    }

    @Test
    fun anArabicExtensionIsALinkToo() {
        assertEquals(listOf("\u062a\u0642\u0631\u064a\u0631.\u0646\u0635:4:1"), locs("\u062a\u0642\u0631\u064a\u0631.\u0646\u0635:4:1: e"))
    }

    @Test
    fun aMixedPathIsTheWholePathNotTheTail() {
        assertEquals(
            listOf("/home/u/\u0645\u0634\u0631\u0648\u0639/build.gradle.kts:7:1"),
            locs("/home/u/\u0645\u0634\u0631\u0648\u0639/build.gradle.kts:7:1: e"),
        )
    }

    @Test
    fun aUrlIsNotAFileLocation() {
        assertTrue(locs("see https://example.com:80/path for details").isEmpty())
        assertTrue(locs("http://localhost:8080/x").isEmpty())
        assertTrue(locs("https://example.com/a/b.js:12:5").isEmpty())
        assertTrue(locs("https://example.com/app.py:12").isEmpty())
    }

    @Test
    fun aWindowsDriveLetterIsStillAPath() {
        assertEquals(listOf("C:\\Users\\x\\main.py:9:2"), locs("C:\\Users\\x\\main.py:9:2: error"))
        assertEquals(listOf("C:/Users/x/main.py:9:2"), locs("C:/Users/x/main.py:9:2: error"))
    }

    @Test
    fun asciiOutputIsUnchanged() {
        assertEquals(listOf("/home/u/app/src/main.py:12:5"), locs("/home/u/app/src/main.py:12:5: SyntaxError: bad"))
        assertEquals(listOf("main.ts:10:4"), locs("main.ts(10,4): error TS1005"))
        assertEquals(listOf("C:\\Users\\x\\main.py:9:2"), locs("C:\\Users\\x\\main.py:9:2: error"))
        assertEquals(listOf("node_modules/pkg/index.js:22:7"), locs("node_modules/pkg/index.js:22:7: err"))
        assertTrue(locs("com.example:8080 refused").isEmpty())
    }
}
