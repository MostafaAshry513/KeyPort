package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Organize Imports: the block at the top of a Python file, sorted and deduplicated, with everything else untouched.
 *
 * What this file proves is the rewrite. What it does NOT prove is the command, the undo step and the toast: those are
 * the activity's, and a row on a build is their evidence.
 */
class PythonImportsTest {

    @Test fun anAlreadySortedFileIsNotRewritten() {
        val src = "import os\nimport sys\nfrom os import path\n\nprint(1)\n"
        val r = PythonImports.organize(src)
        assertFalse(r.changed)
        assertEquals(src, r.text)
        assertEquals("already organized", r.reason)
    }

    @Test fun plainImportsComeBeforeFromImports() {
        val r = PythonImports.organize("from os import path\nimport sys\n\nprint(1)\n")
        assertEquals("import sys\nfrom os import path\n\nprint(1)\n", r.text)
        assertTrue(r.changed)
    }

    @Test fun eachGroupIsOrderedByModule() {
        val r = PythonImports.organize("import sys\nimport os\nfrom zlib import crc32\nfrom abc import ABC\n")
        assertEquals("import os\nimport sys\nfrom abc import ABC\nfrom zlib import crc32\n", r.text)
    }

    @Test fun twoIdenticalStatementsCollapseToOne() {
        val r = PythonImports.organize("import os\nimport os\n")
        assertEquals("import os\n", r.text)
        assertTrue(r.reason.contains("duplicate"))
    }

    @Test fun aCommentAboveAnImportTravelsWithIt() {
        val r = PythonImports.organize("# the zed helper\nimport zed\nimport aaa\n")
        assertEquals("import aaa\n# the zed helper\nimport zed\n", r.text)
    }

    @Test fun theFilesOwnHeaderStaysOnTop() {
        val r = PythonImports.organize("# my module\n\nimport zed\nimport aaa\n")
        assertEquals("# my module\n\nimport aaa\nimport zed\n", r.text)
    }

    @Test fun aParenthesisedImportIsKeptLineForLine() {
        val r = PythonImports.organize("from b import (\n    x,\n    y,\n)\nimport a\n")
        assertEquals("import a\nfrom b import (\n    x,\n    y,\n)\n", r.text)
    }

    @Test fun everythingFromTheFirstNonImportLineOnIsReturnedByteForByte() {
        val tail = "def f():\n    import json\n    return json.dumps({})\n\n\nclass C:\n    pass\n"
        val r = PythonImports.organize("import zlib\nimport os\n\n" + tail)
        assertTrue("the code after the block must be untouched", r.text.endsWith(tail))
        assertEquals("import os\nimport zlib\n\n" + tail, r.text)
    }

    @Test fun aFileWithNoTopLevelImportIsNotTouched() {
        val src = "print(1)\nimport os\n"
        val r = PythonImports.organize(src)
        assertFalse(r.changed)
        assertEquals(src, r.text)
        assertTrue(r.reason.contains("no import statement"))
    }

    @Test fun anImportInsideAConditionIsNotTheBlock() {
        val src = "if True:\n    import os\n"
        val r = PythonImports.organize(src)
        assertFalse(r.changed)
        assertEquals(src, r.text)
    }

    @Test fun aBackslashContinuationIsRefusedRatherThanRewritten() {
        val src = "import a, \\\n    b\nimport os\n"
        val r = PythonImports.organize(src)
        assertFalse(r.changed)
        assertEquals(src, r.text)
        assertTrue(r.reason.contains("backslash"))
    }

    @Test fun theBlockIsSeparatedFromTheCodeByExactlyOneBlankLine() {
        val r = PythonImports.organize("import os\n\n\n\nx = 1\n")
        assertEquals("import os\n\nx = 1\n", r.text)
    }

    @Test fun aFileEndingWithItsImportsDoesNotGainABlankLine() {
        val r = PythonImports.organize("import sys\nimport os\n")
        assertEquals("import os\nimport sys\n", r.text)
    }
}
