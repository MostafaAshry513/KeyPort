package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The docstring stub: what it writes, where it writes it, and the three states it refuses in.
 *
 * The exact text is asserted rather than "contains Args" because the value of a stub is that it is ready to fill in: a
 * stub with the wrong indentation, a repeated default or a parameter spelled differently from the signature costs more to
 * fix than to type.
 */
class PyDocstringTest {

    private fun stub(src: String, line: Int) = PyDocstring.stub(src, line)

    @Test fun aModuleLevelFunctionGetsItsParametersAndReturns() {
        val src = "def fetch(url, timeout=30):\n    pass\n"
        val r = stub(src, 1)
        assertEquals(1, r.insert?.line)
        assertEquals(0, r.insert?.column)
        assertEquals(
            "    \"\"\"TODO: describe fetch.\n" +
                "\n" +
                "    Args:\n" +
                "        url: TODO\n" +
                "        timeout: TODO\n" +
                "\n" +
                "    Returns:\n" +
                "        TODO\n" +
                "    \"\"\"\n",
            r.insert?.text,
        )
    }

    @Test fun aMethodDoesNotDocumentSelf() {
        val src = "class A:\n    def go(self, n):\n        return n\n"
        val r = stub(src, 2)
        assertEquals(2, r.insert?.line)
        val text = r.insert?.text ?: ""
        assertTrue("the stub is indented inside the method: $text", text.startsWith("        \"\"\"TODO: describe go."))
        assertTrue("n is documented", text.contains("            n: TODO"))
        assertTrue("self is not", !text.contains("self"))
    }

    @Test fun defaultsAndTypeHintsAreReadAndDropped() {
        val src = "def f(a: int = 3, b: dict[str, int] = {}) -> int:\n    return a\n"
        val text = stub(src, 1).insert?.text ?: ""
        assertTrue(text.contains("    a: TODO\n"))
        assertTrue(text.contains("    b: TODO\n"))
        assertTrue("the default is not repeated: $text", !text.contains("= 3") && !text.contains("{}"))
        assertTrue("the type hint is not repeated", !text.contains(": int"))
    }

    @Test fun starParametersKeepTheirNamesAndLoseTheirStars() {
        val src = "def f(*args, **kwargs):\n    pass\n"
        val text = stub(src, 1).insert?.text ?: ""
        assertTrue(text.contains("    args: TODO\n"))
        assertTrue(text.contains("    kwargs: TODO\n"))
        assertTrue("no stars in the docstring: $text", !text.contains("*args") && !text.contains("**kwargs"))
    }

    @Test fun aMultiLineSignatureGetsTheStubAfterItsClosingLine() {
        val src = "def f(\n    a,\n    b,\n):\n    pass\n"
        val r = stub(src, 4)
        assertEquals("the stub goes after the line that closes the signature", 4, r.insert?.line)
        val text = r.insert?.text ?: ""
        assertTrue(text.contains("    a: TODO"))
        assertTrue(text.contains("    b: TODO"))
    }

    @Test fun aFunctionThatAlreadyHasADocstringIsLeftAlone() {
        val src = "def f(a):\n    \"\"\"Already documented.\"\"\"\n    return a\n"
        val r = stub(src, 2)
        assertNull(r.insert)
        assertTrue(r.reason.contains("already has a docstring"))
    }

    @Test fun aCaretOutsideAnyFunctionSaysSo() {
        val r = stub("X = 1\n", 0)
        assertNull(r.insert)
        assertTrue(r.reason.contains("not inside a function"))
    }

    @Test fun aFunctionWithNoParametersGetsNoEmptyArgsSection() {
        val text = stub("def ping():\n    pass\n", 1).insert?.text ?: ""
        assertTrue("no Args section: $text", !text.contains("Args:"))
        assertTrue(text.contains("Returns:"))
    }

    @Test fun anUnbalancedSignatureIsRefusedRatherThanGuessed() {
        val r = stub("def f(a, b:\n    pass\n", 1)
        assertNull(r.insert)
        assertTrue(r.reason.contains("unbalanced parenthesis"))
    }

    @Test fun aClassmethodDoesNotDocumentCls() {
        val src = "class A:\n    @classmethod\n    def make(cls, n):\n        return n\n"
        val text = stub(src, 3).insert?.text ?: ""
        assertTrue(!text.contains("cls"))
        assertTrue(text.contains("n: TODO"))
    }

    @Test fun theInnermostFunctionIsTheOneDocumented() {
        val src = "def outer():\n    def inner(a):\n        return a\n    return inner\n"
        val text = stub(src, 2).insert?.text ?: ""
        assertTrue("the inner function's stub: $text", text.startsWith("        \"\"\"TODO: describe inner."))
    }
}
