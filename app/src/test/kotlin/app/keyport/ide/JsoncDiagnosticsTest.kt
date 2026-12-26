package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The jsonc scope has a checker, and the row that says so is here rather than implied.
 *
 * WHY THIS ROW HAD TO EXIST. `source.json.comments` was added to extToScope by the jsonc grammar commit, and every scope
 * in that map must either resolve to a checker or be named on DiagnosticsDispatchTest's checkerless list. It resolved to
 * nothing, so the census failed on a real gap: the file was coloured and had no diagnostics at all.
 *
 * The cheap repair - pointing jsonc at the JSON checker - would have been worse than the gap. checkJson parses with
 * org.json, which does not skip comments, so every valid commented .jsonc file would have been reded. These cases are
 * that sentence as tests: a commented file produces nothing, a broken one still produces exactly one diagnostic, and it
 * points at the character in the file the user is looking at.
 *
 * Under the Robolectric runner for the same reason DiagnosticsDispatchTest is: org.json is the Android stub in a plain
 * JUnit class, and the assertions here are about what the parser actually did.
 */
@RunWith(KpRobolectricRunner::class)
class JsoncDiagnosticsTest {
    @Test fun theJsoncScopeResolvesToItsOwnChecker() {
        assertEquals("jsonc", Diagnostics.checkerFor("source.json.comments"))
        assertEquals("json", Diagnostics.checkerFor("source.json"))
    }

    @Test fun aLineCommentAtTheEndOfAValidFileProducesNothing() {
        assertEquals(emptyList<Diag>(), Diagnostics.check("{\"a\": 1} // note", "source.json.comments"))
    }

    @Test fun aBlockCommentProducesNothing() {
        val src = "{\n  /* a block\n     over two lines */\n  \"a\": 1\n}"
        assertEquals(emptyList<Diag>(), Diagnostics.check(src, "source.json.comments"))
    }

    @Test fun aSlashSlashInsideAStringIsNotACommentAndTheFileStillParses() {
        // the case a naive stripper reds: it blanks from // to the end of the line, taking the closing quote and brace
        assertEquals(emptyList<Diag>(), Diagnostics.check("{\"url\": \"http://x\"} // note", "source.json.comments"))
    }

    @Test fun aBrokenFileWithACommentStillProducesOneDiagnosticAtTheOriginalOffset() {
        val src = "{\n  // note\n  \"a\": \n}"
        val out = Diagnostics.check(src, "source.json.comments")
        assertEquals(1, out.size)
        assertTrue("the diagnostic must land on the line the error is on, not on the comment: $out", out[0].line >= 2)
    }

    @Test fun contentAfterTheValueIsAnErrorInBothFiles() {
        // nextValue() returns the first value and stops, so the checker never saw what came after it: this file parsed
        // clean and was reported fine. Whitespace after the value is still not content.
        assertTrue(Diagnostics.check("{\"a\": 1} garbage", "source.json.comments").isNotEmpty())
        assertTrue(Diagnostics.check("{\"a\": 1} garbage", "source.json").isNotEmpty())
        assertEquals(emptyList<Diag>(), Diagnostics.check("{\"a\": 1}\n\n  ", "source.json"))
    }

    @Test fun plainJsonStillHasNoCommentAndStillRedsOne() {
        // source.json is untouched by all of this: a comment in a .json file is an error and stays one
        assertTrue(Diagnostics.check("{\"a\": 1} // note", "source.json").isNotEmpty())
    }
}
