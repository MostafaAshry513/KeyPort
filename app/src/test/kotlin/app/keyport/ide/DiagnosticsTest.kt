package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DiagnosticsTest {
    @Test fun plainUnbalancedCodeIsStillAnError() {
        val d = Diagnostics.checkBrackets("fun f() {\n  println(1)\n")
        assertTrue(d.isNotEmpty()); assertTrue(d.all { it.severity == 1 })
        assertEquals(1, Diagnostics.checkBrackets("x = 1)\n").single().severity)
    }

    @Test fun validCodeIsClean() {
        assertTrue(Diagnostics.checkBrackets("if (a) { b[1] = \"(\" } // )\n").isEmpty())
    }

    @Test fun jsTemplateLiteralWithBraceIsNotAnError() {
        val d = Diagnostics.checkBrackets("const s = `value: \${a}`; const t = `}`;\n")
        assertTrue(d.none { it.severity == 1 })
    }

    @Test fun kotlinRawStringIsNotAnError() {
        val d = Diagnostics.checkBrackets("val s = \"\"\"\n  a ) b\n\"\"\"\n")
        assertTrue(d.none { it.severity == 1 })
    }

    @Test fun rustLifetimeAndRawStringAreNotErrors() {
        assertTrue(Diagnostics.checkBrackets("fn f<'a>(x: &'a str) -> &'a str { x }\nlet c = '}';\n").none { it.severity == 1 })
        assertTrue(Diagnostics.checkBrackets("let r = r#\"}\"#;\n").none { it.severity == 1 })
    }

    @Test fun jsRegexLiteralIsNotAnError() {
        assertTrue(Diagnostics.checkBrackets("const re = /[(]/g;\nfoo(a, b);\n").none { it.severity == 1 })
    }

    @Test fun detectsUnmodeledMarkers() {
        assertTrue(Diagnostics.hasUnmodeledLiterals("a = `x`"))
        assertFalse(Diagnostics.hasUnmodeledLiterals("a = (b / c) // x\nif (x) { y() }"))
    }
}
