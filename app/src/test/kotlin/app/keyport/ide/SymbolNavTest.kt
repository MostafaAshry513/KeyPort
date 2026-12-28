package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GO: NEXT / PREVIOUS SYMBOL - the next or previous symbol's line from the outline's own extractor, no wrapping at
 * either end and never the symbol the caret is already on.
 */
class SymbolNavTest {
    private val syms = listOf(
        Symbol("A", "class", 0),
        Symbol("f", "fun", 3),
        Symbol("g", "fun", 9),
    )

    @Test fun theNextAndPreviousSymbolsAreFoundByLine() {
        assertEquals("f", SymbolNav.step(syms, 0, true)!!.name)
        assertEquals("g", SymbolNav.step(syms, 3, true)!!.name)
        assertEquals("f", SymbolNav.step(syms, 9, false)!!.name)
        assertEquals("A", SymbolNav.step(syms, 3, false)!!.name)
    }

    @Test fun theCaretOnASymbolsOwnLineStepsPastIt() {
        assertEquals("a symbol is not its own next", "f", SymbolNav.step(syms, 0, true)!!.name)
        assertEquals("and not its own previous either", "f", SymbolNav.step(syms, 9, false)!!.name)
    }

    @Test fun theEndsDoNotWrapAndAnEmptyOutlineHasNothing() {
        assertNull(SymbolNav.step(syms, 9, true))
        assertNull(SymbolNav.step(syms, 0, false))
        assertNull(SymbolNav.step(emptyList(), 0, true))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Next Symbol\", \"\") { stepSymbol(true) }"))
        assertTrue(act.contains("Cmd(\"Go: Previous Symbol\", \"\") { stepSymbol(false) }"))
        assertTrue(act.contains("\"go.nextSymbol\" to { stepSymbol(true) }"))
        assertTrue(act.contains("\"go.prevSymbol\" to { stepSymbol(false) }"))
        val helper = Regex("private fun stepSymbol\\(forward: Boolean\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("SymbolOutline.extract(doc.content.toString(), doc.name)"))
        assertTrue(helper.contains("SymbolNav.step(syms, ed.cursor.leftLine, forward)"))
        assertTrue(helper.contains("ed.jumpToLine(sym.line.coerceIn(0, ed.text.lineCount - 1))"))
        assertTrue(helper.contains("\"No symbol below this one\""))
    }
}
