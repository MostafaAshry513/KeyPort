package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * [SymbolOutline.extract] takes a cap, and only the Python path honoured it: every other language built the whole list
 * and returned it, so a 500 KB stylesheet or a generated JSON file produced tens of thousands of symbols on a phone
 * while the parameter that exists to stop exactly that was ignored. The caller passes 5000 by default, which reads as a
 * guarantee and was not one.
 */
class SymbolOutlineCapTest {
    private val css = (1..50).joinToString("\n") { ".c$it {\n  color: red;\n}" }
    private val json = (1..50).joinToString(",\n") { "  \"k$it\": 1" }.let { "{\n$it\n}" }
    private val html = (1..50).joinToString("\n") { "  <p>x</p>" }.let { "<body>\n$it\n</body>" }

    @Test fun theCapIsHonouredByEveryLanguage() {
        assertEquals(3, SymbolOutline.extract(css, "a.css", maxSymbols = 3).size)
        assertEquals(3, SymbolOutline.extract(json, "a.json", maxSymbols = 3).size)
        assertEquals(3, SymbolOutline.extract(html, "a.html", maxSymbols = 3).size)
        assertEquals(3, SymbolOutline.extract((1..50).joinToString("\n") { "def f$it(): pass" }, "a.py", maxSymbols = 3).size)
    }

    @Test fun aListUnderTheCapIsReturnedWhole() {
        assertEquals(50, SymbolOutline.extract(css, "a.css", maxSymbols = 5000).size)
    }
}
