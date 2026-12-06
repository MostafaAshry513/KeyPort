package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The bracket lexer and the python/json checkers. Every case states the line comment token of the language its snippet
 * is written in, because the lexer used to assume "//" and a bracket inside a "#" comment read as code.
 */
class DiagnosticsTest {
    @Test fun plainUnbalancedCodeIsStillAnError() {
        val d = Diagnostics.checkBrackets("fun f() {\n  println(1)\n", "//")
        assertTrue(d.isNotEmpty()); assertTrue(d.all { it.severity == 1 })
        assertEquals(1, Diagnostics.checkBrackets("x = 1)\n", "//").single().severity)
    }

    @Test fun validCodeIsClean() {
        assertTrue(Diagnostics.checkBrackets("if (a) { b[1] = \"(\" } // )\n", "//").isEmpty())
    }

    @Test fun jsTemplateLiteralWithBraceIsNotAnError() {
        val d = Diagnostics.checkBrackets("const s = `value: \${a}`; const t = `}`;\n", "//")
        assertTrue(d.none { it.severity == 1 })
    }

    @Test fun kotlinRawStringIsNotAnError() {
        val d = Diagnostics.checkBrackets("val s = \"\"\"\n  a ) b\n\"\"\"\n", "//")
        assertTrue(d.none { it.severity == 1 })
    }

    @Test fun rustLifetimeAndRawStringAreNotErrors() {
        assertTrue(Diagnostics.checkBrackets("fn f<'a>(x: &'a str) -> &'a str { x }\nlet c = '}';\n", "//").none { it.severity == 1 })
        assertTrue(Diagnostics.checkBrackets("let r = r#\"}\"#;\n", "//").none { it.severity == 1 })
    }

    @Test fun jsRegexLiteralIsNotAnError() {
        assertTrue(Diagnostics.checkBrackets("const re = /[(]/g;\nfoo(a, b);\n", "//").none { it.severity == 1 })
    }

    @Test fun detectsUnmodeledMarkers() {
        assertTrue(Diagnostics.hasUnmodeledLiterals("a = `x`"))
        assertFalse(Diagnostics.hasUnmodeledLiterals("a = (b / c) // x\nif (x) { y() }"))
    }

    /**
     * The token decides what counts as code. The same text read with "#" leaves the "(" unclosed, because the ")" is
     * inside a comment; read with "//" it looks closed. Before this was a parameter, every language got "//".
     */
    @Test fun theLineCommentTokenDecidesWhetherABracketIsCode() {
        val text = "f(\n# )\n"
        assertEquals(1, Diagnostics.checkBrackets(text, "#").size)
        assertEquals(0, Diagnostics.checkBrackets(text, "//").size)
    }

    @Test fun aDoubleDashTokenWorksForSql() {
        val text = "select f(\n-- )\n"
        assertEquals(1, Diagnostics.checkBrackets(text, "--").size)
    }
}
