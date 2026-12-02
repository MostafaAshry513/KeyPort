package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

/** A buggy or hostile language server must never crash signature help parsing. */
class LspAuditTest {
    private fun sig(params: List<Any?>) = mapOf(
        "signatures" to listOf(mapOf(
            "label" to "f(a, b)",
            "parameters" to params)),
        "activeSignature" to 0, "activeParameter" to 0)

    @Test fun offsetLabelWithinBounds() {
        val h = LspFeatures.parseSignature(sig(listOf(mapOf("label" to listOf(2, 3)))))
        assertEquals("a", h!!.signatures[0].params[0].label)
    }
    @Test fun offsetLabelOutOfBoundsDropped() {
        val h = LspFeatures.parseSignature(sig(listOf(mapOf("label" to listOf(2, 99)))))
        assertTrue(h!!.signatures[0].params.isEmpty())
    }
    @Test fun reversedOffsetsDropped() {
        val h = LspFeatures.parseSignature(sig(listOf(mapOf("label" to listOf(4, 1)))))
        assertTrue(h!!.signatures[0].params.isEmpty())
    }
    @Test fun negativeOffsetDropped() {
        val h = LspFeatures.parseSignature(sig(listOf(mapOf("label" to listOf(-1, 3)))))
        assertTrue(h!!.signatures[0].params.isEmpty())
    }
    @Test fun nonNumberOffsetsDropped() {
        val h = LspFeatures.parseSignature(sig(listOf(mapOf("label" to listOf("x", 3)))))
        assertTrue(h!!.signatures[0].params.isEmpty())
    }
    @Test fun stringLabelStillWorks() {
        val h = LspFeatures.parseSignature(sig(listOf(mapOf("label" to "a"))))
        assertEquals("a", h!!.signatures[0].params[0].label)
    }

    @Test fun nestedPlaceholdersStripInnermostOut() {
        assertEquals("foo(x)", LspFeatures.stripSnippet("foo(\${1:\${2:x}})"))
    }
    @Test fun choiceInsidePlaceholderStrips() {
        assertEquals("foo(a)", LspFeatures.stripSnippet("foo(\${1:\${2|a,b|}})"))
    }
    @Test fun flatSnippetStillStrips() {
        assertEquals("foo(a, )", LspFeatures.stripSnippet("foo(\${1:a}, $2)$0"))
    }
}
