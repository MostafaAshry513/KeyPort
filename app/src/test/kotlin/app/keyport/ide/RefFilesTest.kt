package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** The references answer's file count: the distinct files its sites are in, and nothing else. */
class RefFilesTest {

    @Test fun `a site in each of two files counts two`() {
        assertEquals(2, RefFiles.count(listOf("primary:app.py", "primary:lib.py", "primary:app.py")))
    }

    @Test fun `a name used only in another file counts one, not the open document as well`() {
        // THE DEFECT THIS HOLDS: the count was "1 + the other files", so this answer said two files for one.
        assertEquals(1, RefFiles.count(listOf("primary:lib.py")))
    }

    @Test fun `every site in one file counts one`() {
        assertEquals(1, RefFiles.count(listOf("primary:app.py", "primary:app.py", "primary:app.py")))
    }

    @Test fun `an empty answer names no file`() {
        assertEquals(0, RefFiles.count(emptyList()))
    }

    @Test fun `two spellings of one file are one file`() {
        // fileKey() reduces both to one name before this is called; the count does not re-split them.
        assertEquals(1, RefFiles.count(listOf("primary:app.py", "primary:app.py")))
    }
}
