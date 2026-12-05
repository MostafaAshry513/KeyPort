package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The server copy of a local tab keeps the file name as written, non-Latin included.
 *
 * The name used to be built with `[^A-Za-z0-9._-]`, so `تقرير.py` became `_____.py` and a file with a
 * non-Latin extension lost the extension entirely: `Tasks.runner()` then saw `_` instead of the real
 * extension, so "run current file" could not even name the language it did not know.
 */
class TasksRunNameTest {

    @Test
    fun aNonLatinNameKeepsItsLetters() {
        assertEquals("abcd1234_\u062a\u0642\u0631\u064a\u0631.py", Tasks.remoteRunName("abcd1234-5678", "\u062a\u0642\u0631\u064a\u0631.py"))
    }

    @Test
    fun aNonLatinExtensionSurvives() {
        assertEquals("abcd1234_\u0645\u0644\u0641.\u0646\u0635", Tasks.remoteRunName("abcd1234", "\u0645\u0644\u0641.\u0646\u0635"))
    }

    @Test
    fun asciiNamesAreUnchanged() {
        assertEquals("abcd1234_main.py", Tasks.remoteRunName("abcd1234", "main.py"))
        assertEquals("abcd1234_.hidden.py", Tasks.remoteRunName("abcd1234", ".hidden.py"))
        assertEquals("abcd1234_a-b_c.py", Tasks.remoteRunName("abcd1234", "a-b c.py"))
    }

    @Test
    fun charactersThatAreNotNameCharactersStillBecomeUnderscores() {
        assertEquals("abcd1234_a_b.py", Tasks.remoteRunName("abcd1234", "a\$b.py"))
        assertEquals("abcd1234_a_b.py", Tasks.remoteRunName("abcd1234", "a'b.py"))
        assertEquals("abcd1234_a_b.py", Tasks.remoteRunName("abcd1234", "a\u0000b.py"))
    }

    @Test
    fun theTabPrefixIsStillTheFirstEightCharacters() {
        assertEquals("abcdefgh_x.py", Tasks.remoteRunName("abcdefgh", "x.py"))
        assertEquals("abcdefgh_x.py", Tasks.remoteRunName("abcdefgh1234", "x.py"))
        assertEquals("abcd_x.py", Tasks.remoteRunName("abcd", "x.py"))
    }
}
