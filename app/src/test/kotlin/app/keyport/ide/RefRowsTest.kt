package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * EVERY REFERENCES ROW NAMES ITS FILE.
 *
 * The list printed a bare "line:column" for a location inside the document being searched and a file name only for the
 * others, so four references in two files read as four anonymous lines - the reader had to open each one to find out
 * where it was. RefRows.label is what a row says, and this holds it without a device.
 */
class RefRowsTest {

    @Test fun aRowInTheOpenDocumentNamesTheOpenDocument() {
        assertEquals("app.py:6:5", RefRows.label("app.py", 6, 5))
    }

    @Test fun aRowInAnotherFileNamesThatFile() {
        assertEquals("lib.py:1:5", RefRows.label("lib.py", 1, 5))
    }

    @Test fun aServerCopySaysSoAfterThePosition() {
        assertEquals("lib.py:1:5 (server copy)", RefRows.label("lib.py", 1, 5, serverCopy = true))
    }

    @Test fun thePositionIsPrintedAsGiven() {
        // The caller passes one-based numbers, which is what the list has always shown; the rule must not shift them.
        assertEquals("a.py:1:1", RefRows.label("a.py", 1, 1))
        assertEquals("a.py:120:7", RefRows.label("a.py", 120, 7))
    }

    @Test fun aCallerCanDisambiguateTwoFilesWithTheSameName() {
        // The rule draws whatever name it is given, so a caller that has two app.py files can pass a longer name without
        // this changing: the row still reads file, line, column.
        assertEquals("src/app.py:3:2", RefRows.label("src/app.py", 3, 2))
    }
}
