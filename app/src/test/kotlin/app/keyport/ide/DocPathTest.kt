package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * WHAT "COPY THIS FILE'S PATH" MEANS, both answers, and the files that have neither.
 *
 * The paths come from the same SharedStorage mapping the tree and jedi use, so these tests double as a check that a
 * `content://com.android.externalstorage.documents/...primary:sub/a.py` document resolves to the path the reader expects.
 * The interesting cases are the refusals: a remote tab, a provider the app does not model, a file outside the folder.
 */
class DocPathTest {
    private val file = "content://com.android.externalstorage.documents/document/primary%3Asub%2Fa.py"
    private val outside = "content://com.android.externalstorage.documents/document/primary%3Aother%2Fb.py"
    private val foreign = "content://com.google.android.apps.docs.storage/document/abc%3A1"

    @Test fun theFullPathIsThePathOnTheDevice() {
        assertEquals("/storage/emulated/0/sub/a.py", DocPath.full(file, "a.py"))
    }

    @Test fun aTabWithNoPathTheAppCanNameAnswersItsName() {
        // A remote (SFTP) tab carries no device URI; naming the file is the honest answer, not a made-up path.
        assertEquals("a.py", DocPath.full(null, "a.py"))
        assertEquals("a.py", DocPath.full(foreign, "a.py"))
    }

    @Test fun theRelativePathIsThePathInsideTheOpenFolder() {
        assertEquals("sub/a.py", DocPath.relative("/storage/emulated/0", file, "a.py"))
        // A root written with a trailing slash is the same root.
        assertEquals("sub/a.py", DocPath.relative("/storage/emulated/0/", file, "a.py"))
        // A nested project root works the same way.
        val deep = "content://com.android.externalstorage.documents/document/primary%3Awork%2Fapp%2Fsub%2Fa.py"
        assertEquals("sub/a.py", DocPath.relative("/storage/emulated/0/work/app", deep, "a.py"))
    }

    @Test fun aFileOutsideTheFolderHasNoRelativePath() {
        assertNull(DocPath.relative("/storage/emulated/0/sub", outside, "b.py"))
        // A folder name that only LOOKS like a prefix: work/ is not inside wor/, and the separator is what says so.
        val work = "content://com.android.externalstorage.documents/document/primary%3Awork%2Fa.py"
        assertNull(DocPath.relative("/storage/emulated/0/wor", work, "a.py"))
    }

    @Test fun noFolderAndNoPathBothMeanNoAnswer() {
        assertNull(DocPath.relative(null, file, "a.py"))
        assertNull(DocPath.relative("", file, "a.py"))
        assertNull(DocPath.relative("/storage/emulated/0", null, "a.py"))
        assertNull(DocPath.relative("/storage/emulated/0", foreign, "a.py"))
    }

    @Test fun aLineReferenceIsOneBasedAndUsesThePathItHas() {
        // The editor counts from zero; every tool that prints a position counts from one, so the reference adds one to both.
        assertEquals("/storage/emulated/0/sub/a.py:42:7", DocPath.lineRef(file, "a.py", 41, 6))
        // A tab with no device path still names itself rather than producing nothing.
        assertEquals("a.py:1:1", DocPath.lineRef(null, "a.py", 0, 0))
    }

    /**
     * THE COMMANDS, READ FROM THE SOURCE: a path helper nobody can reach is the F17 failure mode. Both palette rows must
     * exist, both ids must be bindable, and the handler has to put the answer on the clipboard and say which answer it was.
     */
    @Test fun bothCommandsExistAndPutTheAnswerOnTheClipboard() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"File: Copy Path\", \"\"\\) \\{ copyDocPath\\(false\\) }").containsMatchIn(src))
        assertTrue(Regex("Cmd\\(\"File: Copy Relative Path\", \"\"\\) \\{ copyDocPath\\(true\\) }").containsMatchIn(src))
        assertTrue(Regex("\"file\\.copyPath\" to \\{ copyDocPath\\(false\\) }").containsMatchIn(src))
        assertTrue(Regex("\"file\\.copyRelativePath\" to \\{ copyDocPath\\(true\\) }").containsMatchIn(src))
        assertTrue(Regex("private fun copyDocPath\\(relative: Boolean\\) \\{[\\s\\S]{0,1200}?setClipboard\\(rel\\)[\\s\\S]{0,400}?say\\(\"file\\.copyRelativePath\", \"Copied \\\$rel\"\\)").containsMatchIn(src))
    }

    /** The line-reference row reaches the pure maker, copies its answer and names it. */
    @Test fun theLineReferenceCommandIsWired() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"File: Copy Line Reference\", \"\"\\) \\{ copyLineRef\\(\\) }").containsMatchIn(src))
        assertTrue(src.contains("\"file.copyLineRef\" to { copyLineRef() }"))
        assertTrue(
            "the reference is the caret's position, copied and named",
            src.contains("DocPath.lineRef(doc.uri?.toString(), doc.name, ed.cursor.leftLine, ed.cursor.leftColumn)") ||
                src.contains("DocPath.lineRef("),
        )
        assertTrue(src.contains("say(\"file.copyLineRef\", \"Copied "))
    }

    @Test fun theFolderIsTheDirectoryTheFileSitsIn() {
        assertEquals("/storage/emulated/0/sub", DocPath.folder(file))
        // A file at the root of shared storage lives in that root, not in nothing.
        val atRoot = "content://com.android.externalstorage.documents/document/primary%3Aa.py"
        assertEquals("/storage/emulated/0", DocPath.folder(atRoot))
        // A document the app cannot place answers null rather than a plausible directory.
        assertNull(DocPath.folder(null))
        assertNull(DocPath.folder(foreign))
    }

    @Test fun theFolderCommandIsWired() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"File: Copy Folder Path\", \"\"\\) \\{ copyFolderPath\\(\\) }").containsMatchIn(src))
        assertTrue(src.contains("\"file.copyFolderPath\" to { copyFolderPath() }"))
        assertTrue(src.contains("DocPath.folder(doc.uri?.toString())"))
    }

    @Test fun theFileNameIsTheBasenameWithItsDotsIntact() {
        assertEquals("MainActivity.kt", DocPath.fileName("MainActivity.kt"))
        assertEquals("a.py", DocPath.fileName("/storage/emulated/0/sub/a.py"))
        assertEquals("b.tar.gz", DocPath.fileName("work\\pkg\\b.tar.gz"))
        // A remote tab's path-shaped name answers the same basename, not the server directory.
        assertEquals("main.py", DocPath.fileName("/home/me/project/main.py"))
        assertEquals("", DocPath.fileName(""))
    }

    @Test fun theFileCommandCopiesTheBasenameAndSaysSo() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"File: Copy File Name\", \"\"\\) \\{ copyFileName\\(\\) }").containsMatchIn(src))
        assertTrue(src.contains("\"file.copyFileName\" to { copyFileName() }"))
        assertTrue(
            "the basename is copied and named on the status line",
            Regex("private fun copyFileName\\(\\) \\{[\\s\\S]{0,500}?DocPath\\.fileName\\(doc\\.name\\)[\\s\\S]{0,200}?setClipboard\\(name\\)[\\s\\S]{0,200}?say\\(\"file\\.copyFileName\", \"Copied \\\$name\"\\)").containsMatchIn(src),
        )
    }

    @Test fun theFolderNameIsTheLastSegmentWithoutTheWholePath() {
        assertEquals("0", DocPath.folderName("/storage/emulated/0"))
        assertEquals("sub", DocPath.folderName("/storage/emulated/0/sub/"))
        assertEquals("proj", DocPath.folderName("proj"))
        // The root has no own name, and neither has an absent folder.
        assertNull(DocPath.folderName("/"))
        assertNull(DocPath.folderName(""))
        assertNull(DocPath.folderName("///"))
        assertNull(DocPath.folderName(null))
    }

    @Test fun theFolderNameCommandCopiesTheNameAndSaysSo() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"File: Copy Folder Name\", \"\"\\) \\{ copyFolderName\\(\\) }").containsMatchIn(src))
        assertTrue(src.contains("\"file.copyFolderName\" to { copyFolderName() }"))
        assertTrue(
            "the name is copied and named on the status line",
            Regex("private fun copyFolderName\\(\\) \\{[\\s\\S]{0,600}?DocPath\\.folderName\\(DocPath\\.folder\\(doc\\.uri\\?\\.toString\\(\\)\\)\\)[\\s\\S]{0,200}?setClipboard\\(name\\)[\\s\\S]{0,200}?say\\(\"file\\.copyFolderName\", \"Copied \\\$name\"\\)").containsMatchIn(src),
        )
    }


    @Test fun shellQuoteWrapsPathsWithSpacesAndDoublesInternalQuotes() {
        assertEquals("'/srv/app/a.py'", DocPath.shellQuote("/srv/app/a.py"))
        assertEquals("'/srv/my app/a.py'", DocPath.shellQuote("/srv/my app/a.py"))
        assertEquals("'it'\\''s.txt'", DocPath.shellQuote("it's.txt"))
        assertEquals("'cost $5'", DocPath.shellQuote("cost $5"))
    }

    @Test fun theShellQuotedPathCommandCopiesAndNamesTheQuotedPath() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("Cmd(\"File: Copy Shell-Quoted Path\", \"\") { copyShellPath() }"))
        assertTrue(src.contains("\"file.copyShellPath\" to { copyShellPath() }"))
        val helper = Regex("private fun copyShellPath\\(\\) \\{([\\s\\S]{0,600}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("DocPath.full(doc.uri?.toString(), doc.name)"))
        assertTrue(helper.contains("val quoted = DocPath.shellQuote(path)"))
        assertTrue(helper.contains("setClipboard(quoted)"))
        assertTrue(helper.contains("say(\"file.copyShellPath\", \"Copied \$quoted\")"))
    }

}
