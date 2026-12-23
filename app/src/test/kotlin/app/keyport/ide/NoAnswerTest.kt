package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The three facts an empty answer can mean, and the one that used to be reported as another.
 *
 * The device cannot time the window this fix is about - a keystroke and a key press inside the same 800 ms debounce - so
 * the decision is tested where both inputs are arguments. What this does NOT prove: that the debounced checker behaves the
 * same way on a device. That behaviour is unchanged by this code and stays unmeasured here.
 */
class NoAnswerTest {
    private val broken = Diag(3, 0, 1, "invalid syntax", "python", "E999", "parse")
    private val ordinary = Diag(1, 4, 2, "undefined name 'thing'", "pyflakes", null, null)

    @Test fun cachedListCleanAndCurrentBufferBrokenSaysParse() {
        var checks = 0
        val d = NoAnswer.decide(cached = emptyList(), sent = true, checkCurrent = { checks++; listOf(broken) })
        assertEquals(NoAnswer.Kind.PARSE, d.kind)
        assertEquals(3, d.parse?.line)
        assertEquals(1, checks)
    }

    @Test fun cachedListCarryingTheParseErrorIsUsedWithoutReChecking() {
        var checks = 0
        val d = NoAnswer.decide(cached = listOf(broken), sent = true, checkCurrent = { checks++; emptyList() })
        assertEquals(NoAnswer.Kind.PARSE, d.kind)
        assertEquals(0, checks)          // the optimisation is a claim, and it is asserted here
    }

    @Test fun cleanBufferWithNoMatchStillSaysNoDefinition() {
        var checks = 0
        val d = NoAnswer.decide(cached = emptyList(), sent = true, checkCurrent = { checks++; listOf(ordinary) })
        assertEquals(NoAnswer.Kind.PLAIN, d.kind)
        assertNull(d.parse)
        assertEquals(1, checks)
    }

    @Test fun aDocumentTheServerNeverGotIsItsOwnSentence() {
        val d = NoAnswer.decide(cached = emptyList(), sent = false, checkCurrent = { emptyList() })
        assertEquals(NoAnswer.Kind.NOT_SENT, d.kind)
    }

    @Test fun aBrokenBufferOutranksAnUnsentDocument() {
        val d = NoAnswer.decide(cached = emptyList(), sent = false, checkCurrent = { listOf(broken) })
        assertEquals(NoAnswer.Kind.PARSE, d.kind)
    }

    @Test fun aCheckerThatThrowsIsNotAParseError() {
        val d = NoAnswer.decide(cached = emptyList(), sent = true, checkCurrent = { throw IllegalStateException("no runner") })
        assertEquals(NoAnswer.Kind.PLAIN, d.kind)
    }
}
