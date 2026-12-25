package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The signature bar says which parameter the caret is in by counting the commas already typed, because the in-process
 * jedi path has no activeParameter to read. Counting is the part that can be quietly wrong, so it is here rather than
 * inside the editor.
 */
class SignatureTextTest {
    @Test fun theParameterTheCaretIsInIsMarked() {
        val label = "join(a: StrPath, *paths: StrPath) -> str"
        assertEquals("$label   > a: StrPath", SignatureText.withActive(label, 0))
        assertEquals("$label   > *paths: StrPath", SignatureText.withActive(label, 1))
    }

    @Test fun aCommaInsideAParameterDoesNotMoveTheMarker() {
        val label = "f(a: Dict[str, int], b: int)"
        assertEquals("$label   > a: Dict[str, int]", SignatureText.withActive(label, 0))
        assertEquals("$label   > b: int", SignatureText.withActive(label, 1))
    }

    @Test fun aSignatureWithoutParametersIsLeftAlone() {
        assertEquals("getcwd() -> str", SignatureText.withActive("getcwd() -> str", 0))
        assertEquals("some_label", SignatureText.withActive("some_label", 0))
    }

    @Test fun aCommaInsideAStringDefaultBelongsToThatParameter() {
        // What jedi prints for a function whose defaults are punctuation. Splitting on the comma inside ",", made four
        // parameters out of two and marked `punct="` after one comma was typed.
        val label = "greet(name, punct=\",\", sep=\" \")"
        assertEquals("$label   > name", SignatureText.withActive(label, 0))
        assertEquals("$label   > punct=\",\"", SignatureText.withActive(label, 1))
        assertEquals("$label   > sep=\" \"", SignatureText.withActive(label, 2))
        assertEquals("two parameters, not four", 2, SignatureText.splitTopLevel("name, punct=\",\", sep=\" \"").size - 1)
    }

    @Test fun aBracketInsideAStringDoesNotChangeTheDepth() {
        val label = "f(a=\"(\", b=1)"
        assertEquals("$label   > a=\"(\"", SignatureText.withActive(label, 0))
        assertEquals("$label   > b=1", SignatureText.withActive(label, 1))
    }

    @Test fun anEscapedQuoteDoesNotEndTheString() {
        val inside = "a=\"a\\\",b\", c=2"
        val parts = SignatureText.splitTopLevel(inside)
        assertEquals(2, parts.size)
        assertEquals("a=\"a\\\",b\"", parts[0])
        assertEquals(" c=2", parts[1])
    }

    @Test fun aCommaPastTheLastParameterLeavesTheLabelAsItWas() {
        val label = "join(a, b)"
        assertEquals(label, SignatureText.withActive(label, 2))
    }
}
