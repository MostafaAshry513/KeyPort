package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE: COPY THIS FILE'S URI - a device path as `file://` with every byte outside the unreserved set percent-encoded, and
 * a path that is already a URI left alone.
 */
class FileUriTest {
    @Test fun aPlainPathBecomesAFileUri() {
        assertEquals("file:///storage/emulated/0/kpproj/a.py", FileUri.of("/storage/emulated/0/kpproj/a.py"))
    }

    @Test fun spacesHashesAndQueriesAreEncoded() {
        assertEquals("file:///storage/emulated/0/My%20Notes/a%231.txt", FileUri.of("/storage/emulated/0/My Notes/a#1.txt"))
        assertEquals("file:///a%3Fb%26c", FileUri.of("/a?b&c"))
        assertEquals("a unicode name is encoded as UTF-8", "file:///%D9%85%D9%84%D9%81.txt", FileUri.of("/ملف.txt"))
    }

    @Test fun aRelativePathGetsTheRootSlash() {
        assertEquals("file:///notes.md", FileUri.of("notes.md"))
    }

    @Test fun somethingThatIsAlreadyAUriIsLeftAlone() {
        assertEquals("content://com.android.externalstorage.documents/document/primary%3Aa.py",
            FileUri.of("content://com.android.externalstorage.documents/document/primary%3Aa.py"))
        assertEquals("https://example.com/a b", FileUri.of("https://example.com/a b"))
    }

    @Test fun nothingToConvertIsRefused() {
        assertNull(FileUri.of(""))
        assertNull(FileUri.of("   "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Copy This File's URI\", \"\") { copyThisFileUri() }"))
        assertTrue(act.contains("\"file.copyFileUri\" to { copyThisFileUri() }"))
        val helper = Regex("private fun copyThisFileUri\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("FileUri.of(DocPath.full(doc.uri?.toString(), doc.name))"))
        assertTrue(helper.contains("setClipboard(uri)"))
        assertTrue(helper.contains("\"This tab has no path\""))
    }
}
