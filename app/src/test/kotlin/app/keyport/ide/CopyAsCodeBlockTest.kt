package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COPY THE SELECTION AS A CODE BLOCK - the selection in a fence whose language tag comes from the tab's own
 * scope, sanitised by the same builder Wrap in Code Block uses, and refused when nothing is selected.
 */
class CopyAsCodeBlockTest {
    @Test fun theFenceCarriesTheTabsLanguage() {
        val tag = MdCodeBlock.infoString(Syntax.languageName("source.python", "a.py"))
        assertEquals("python", tag)
        assertEquals("```python\nx = 1\n```", MdCodeBlock.wrap("x = 1", tag))
    }

    @Test fun aPlainTextTabGetsAPlainTagAndAMultiWordNameIsOneWord() {
        assertEquals("plain", MdCodeBlock.infoString(Syntax.languageName("text.plain", "a.txt")))
        assertEquals("a multi-word display name keeps its first word", "json", MdCodeBlock.infoString(Syntax.languageName("source.json.comments", "a.json")))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Copy the Selection as a Code Block\", \"\") { copySelectionAsCodeBlock() }"))
        assertTrue(act.contains("\"edit.copyFence\" to { copySelectionAsCodeBlock() }"))
        val helper = Regex("private fun copySelectionAsCodeBlock\\(\\) \\{([\\s\\S]{0,1000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.copyFence\", \"Select the code to copy first\"); return }"))
        assertTrue(helper.contains("val tag = MdCodeBlock.infoString(Syntax.languageName(doc.scope, doc.name))"))
        assertTrue(helper.contains("val out = MdCodeBlock.wrap(body, tag)"))
        assertTrue(helper.contains("setClipboard(out)"))
    }
}
