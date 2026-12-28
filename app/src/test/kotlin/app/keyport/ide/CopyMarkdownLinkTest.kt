package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE: COPY AS MARKDOWN LINK - `[name](path)` on the clipboard, shaped by the same `MdInline.link` Insert Link uses,
 * so brackets in the name are escaped and a path with spaces gets the `<...>` form.
 */
class CopyMarkdownLinkTest {
    @Test fun theLinkIsTheNameAndThePath() {
        assertEquals("[notes.md](/sdcard/notes.md)", MdInline.link("notes.md", "/sdcard/notes.md"))
    }

    @Test fun theEscapingIsTheBuildersNotThisCommands() {
        assertEquals("brackets in the name are escaped", "[a\\[b\\].md](/x/y.md)", MdInline.link("a[b].md", "/x/y.md"))
        assertEquals("a path with spaces gets the angle-bracket form", "[n.md](</a b/n.md>)", MdInline.link("n.md", "/a b/n.md"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Copy as Markdown Link\", \"\") { copyMarkdownLink() }"))
        assertTrue(act.contains("\"file.copyMarkdownLink\" to { copyMarkdownLink() }"))
        val helper = Regex("private fun copyMarkdownLink\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("val name = DocPath.fileName(doc.name)"))
        assertTrue(helper.contains("val path = DocPath.full(doc.uri?.toString(), doc.name)"))
        assertTrue(helper.contains("MdInline.link(name, path)"))
        assertTrue(helper.contains("setClipboard(link)"))
        assertTrue(helper.contains("\"This tab has no path to link\""))
    }
}
