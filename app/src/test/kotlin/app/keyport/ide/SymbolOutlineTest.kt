package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SymbolOutline is what Alt+O lists for every language that is not Python, and nothing tested it: PY5 asserts that
 * the outline jumps to the first symbol, so a rule that silently stops matching - or one that starts matching
 * control flow - is the failure this file is for.
 *
 * The rules are heuristics, so these tests pin the properties the heuristic promises rather than every regex: the
 * kind and name a symbol gets, that its line is 0-based and really is the line it came from, that comments and
 * string bodies do not produce symbols, and that the constructs the rules explicitly exclude (C control flow, Java
 * method-shaped keywords) stay excluded.
 */
class SymbolOutlineTest {
    private fun outline(text: String, file: String, max: Int = 5000) = SymbolOutline.extract(text, file, max)

    @Test fun kotlinFindsClassesFunctionsAndProperties() {
        val src = """
            package demo

            data class Foo(val a: Int)

            fun bar(x: Int): Int {
                return x
            }

            private val baz = 1
        """.trimIndent()
        val syms = outline(src, "Demo.kt")
        assertEquals(listOf("Foo" to "class", "bar" to "fun", "baz" to "val"), syms.map { it.name to it.kind })
    }

    @Test fun aLineIsTheLineTheSymbolCameFrom() {
        // 0-based, and the invariant is that the line really contains the name - a rule that matched but reported a
        // neighbouring line would jump the caret somewhere else while every name assertion above still passed
        val src = "class A\n\nfun b() {}\n\nclass C"
        val lines = src.split('\n')
        for (s in outline(src, "A.kt")) {
            assertTrue("line ${s.line} is inside the file", s.line in lines.indices)
            assertTrue(
                "line ${s.line} ('${lines[s.line]}') contains the symbol name '${s.name}'",
                lines[s.line].contains(s.name),
            )
        }
    }

    @Test fun commentsProduceNoSymbols() {
        val src = """
            // fun notReal() {}
            /* class AlsoNotReal */
            class Real
        """.trimIndent()
        assertEquals(listOf("Real"), outline(src, "A.kt").map { it.name })
    }

    @Test fun cControlFlowIsNotAFunction() {
        // the C rule has a negative lookahead for exactly these words; without it "if (" and "while (" parse as
        // functions and the outline fills with noise
        // two ways a control-flow head can look like a function: indented and at column 0. Both are kept out of the
        // outline because the C rule needs an identifier followed by "(" - "while (y)" has no identifier in that
        // position. The rule's negative lookahead is a second guard for the same words, and removing it changes nothing
        // this fixture can observe, so this method does not claim to pin it. What it does pin is that the outline never
        // offers control flow, which is the property the outline is read for
        val src = """
            #include <stdio.h>

            int main(void)
            {
                while (x)
                    x--;
                return 0;
            }

            static int helper(void)
            {
            while (y)
                y--;
            return 1;
            }
        """.trimIndent()
        val names = outline(src, "a.c").map { it.name }
        assertEquals("the two real functions, and neither control-flow head", listOf("main", "helper"), names)
    }

    @Test fun javaMethodShapedKeywordsAreSkipped() {
        val src = """
            public class A {
                public void real() { }
                if (x) { }
                while (y) { }
            }
        """.trimIndent()
        val names = outline(src, "A.java").map { it.name }
        assertEquals(listOf("A", "real"), names)
    }

    @Test fun pythonNestsMethodsUnderTheirClass() {
        val src = """
            class Greeter:
                def hello(self):
                    return 1

            def top():
                return 2
        """.trimIndent()
        val syms = outline(src, "a.py")
        assertEquals(listOf("Greeter" to "class", "hello" to "method", "top" to "def"), syms.map { it.name to it.kind })
        assertEquals("a method sits one level below its class", 1, syms[1].level)
        assertEquals("a top-level def is level 0", 0, syms[2].level)
    }

    @Test fun pythonSkipsTripleQuotedStrings() {
        // built from a variable rather than written inside a raw string: a backslash is not an escape inside """...""",
        // so \"\"\" there is six literal characters and the fixture would not contain a docstring at all
        val q = "\"\"\""
        val src = listOf(
            "def real():",
            "    $q",
            "    def fake():",
            "        pass",
            "    $q",
            "    return 1",
        ).joinToString("\n")
        assertEquals(listOf("real"), outline(src, "a.py").map { it.name })
    }

    @Test fun markdownHeadingsCarryTheirDepthAndFencesAreSkipped() {
        val src = """
            # Title
            ### Deep
            ```
            # not a heading
            ```
            ## Last
        """.trimIndent()
        val syms = outline(src, "a.md")
        assertEquals(listOf("Title" to 0, "Deep" to 2, "Last" to 1), syms.map { it.name to it.level })
    }

    @Test fun anUnknownLanguageHasNoOutline() {
        assertEquals(emptyList<Symbol>(), outline("whatever", "file.zzz"))
        assertEquals("python", SymbolOutline.languageFor("a.py"))
        assertEquals("docker", SymbolOutline.languageFor("Dockerfile"))
        assertEquals("docker", SymbolOutline.languageFor("dockerfile.dev"))
        assertEquals("c", SymbolOutline.languageFor("a.hpp"))
    }

    @Test fun theSymbolCapIsHonoured() {
        val src = (1..20).joinToString("\n") { "class C$it" }
        assertEquals(3, outline(src, "A.kt", max = 3).size)
        assertEquals(20, outline(src, "A.kt", max = 5000).size)
    }
}
