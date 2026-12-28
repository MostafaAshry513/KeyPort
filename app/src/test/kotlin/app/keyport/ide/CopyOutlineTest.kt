package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GO: COPY THE OUTLINE - the file's symbols as text through the same `SymbolOutline.extract` the outline list uses, so
 * the two cannot disagree about what a symbol is; large-file mode and a symbol-less file are refused.
 */
class CopyOutlineTest {
    @Test fun theSameExtractorFeedsBothTheListAndTheCopy() {
        val syms = SymbolOutline.extract("class A:\n    def f(self):\n        pass\n", "a.py")
        assertTrue("the extractor finds the class and the method", syms.size >= 2)
        val text = syms.joinToString("\n") { s -> "  ".repeat(s.level) + s.kind + " " + s.name + "  :" + (s.line + 1) }
        assertTrue(text.contains("class A"))
        assertTrue(text.contains(":1"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Copy the Outline\", \"\") { copyOutline() }"))
        assertTrue(act.contains("\"go.copyOutline\" to { copyOutline() }"))
        val helper = Regex("private fun copyOutline\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.light || doc.readOnly) { say(\"go.copyOutline\", \"Outline is off in large-file mode\"); return }"))
        assertTrue(helper.contains("SymbolOutline.extract(doc.content.toString(), doc.name)"))
        assertTrue(helper.contains("setClipboard(text)"))
        assertTrue(helper.contains("\"No symbols found\""))
    }
}
