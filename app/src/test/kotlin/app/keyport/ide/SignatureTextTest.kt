package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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

    @Test fun theBarKeepsTheMarkerAndShortensTheSignature() {
        // A generated stub with twelve parameters: the signature is 214 characters against a bar that holds about forty,
        // and the marker is the only thing the bar exists to say.
        val label = "generated(" + (1..12).joinToString(", ") { "argument_number_$it: SomeType = Default$it" } + ") -> str"
        assertTrue("the fixture is long enough to matter", label.length > 200)
        val out = SignatureText.bar(label, 3)
        assertTrue("the bar is capped: ${out.length}", out.length <= SignatureText.BAR_MAX)
        assertTrue("the marker survives the cap: $out", out.endsWith("> argument_number_4: SomeType = Default4"))
        assertTrue("and the label is what gave way", out.contains("\u2026"))
    }

    @Test fun aSignatureThatFitsIsUntouched() {
        val label = "join(a, b)"
        assertEquals("$label   > b", SignatureText.bar(label, 1))
    }

    @Test fun aMarkerLongerThanTheBarIsStillCut() {
        val label = "f(" + "x".repeat(300) + ")"
        val out = SignatureText.bar(label, 0)
        assertTrue(out.length <= SignatureText.BAR_MAX)
    }

    @Test fun theLanguageServerPathUsesTheSameCap() {
        assertEquals(20, SignatureText.cap("x".repeat(100), 20).length)
        assertEquals("short", SignatureText.cap("short", 20))
    }

    @Test fun aCommaPastTheLastParameterLeavesTheLabelAsItWas() {
        val label = "join(a, b)"
        assertEquals(label, SignatureText.withActive(label, 2))
    }

    @Test fun anIndexInsideTheListIsKept() {
        assertEquals(1, SignatureText.pick(2, 1))
        assertEquals(0, SignatureText.pick(1, 0))
    }

    @Test fun anIndexPastTheListFallsBackToTheFirstSignature() {
        // pylsp sends one signature and index 0; a server that answers two and points past them must not blank the bar.
        assertEquals(0, SignatureText.pick(1, 1))
        assertEquals(0, SignatureText.pick(2, 7))
    }

    @Test fun aNegativeIndexFallsBackToTheFirstSignature() {
        assertEquals(0, SignatureText.pick(1, -1))
    }

    @Test fun anEmptyListHasNoIndexAtAll() {
        assertEquals(0, SignatureText.pick(0, 0))
    }
}
