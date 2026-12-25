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
        // a default value or a generic with its own comma belongs to the parameter it sits in
        val label = "f(a: Dict[str, int], b: int)"
        assertEquals("$label   > a: Dict[str, int]", SignatureText.withActive(label, 0))
        assertEquals("$label   > b: int", SignatureText.withActive(label, 1))
    }

    @Test fun aSignatureWithoutParametersIsLeftAlone() {
        assertEquals("getcwd() -> str", SignatureText.withActive("getcwd() -> str", 0))
        assertEquals("some_label", SignatureText.withActive("some_label", 0))
    }

    @Test fun aCommaPastTheLastParameterLeavesTheLabelAsItWas() {
        // the caret is inside a nested call: the count is larger than this signature's parameter list
        val label = "join(a, b)"
        assertEquals(label, SignatureText.withActive(label, 2))
    }
}
