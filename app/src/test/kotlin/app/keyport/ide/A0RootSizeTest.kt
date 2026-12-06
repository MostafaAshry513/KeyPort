package app.keyport.ide

import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RuntimeEnvironment
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The root BEFORE the pair, measured with no compose in the class at all so it cannot perturb what it measures.
 * Its name sorts before ChromeScreenshotTest, so it is the first class in the run.
 *
 * Why this exists: the palette derives its width as 560dp when maxWidth >= 600dp and 420dp otherwise, and its top
 * padding as 4dp when maxHeight < 480dp and 48dp otherwise. If the display configuration after the two producer
 * classes differs from the one before them, the same component composes at a different geometry and every
 * cross-class result about "the palette hangs" is really about the root.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class A0RootSizeTest {
    @Test fun a0RootSizeBeforeThePair() {
        val q = RuntimeEnvironment.getQualifiers()
        println("ARM_ROOT_PRE QUALIFIERS=$q")
        assertTrue("qualifier string is empty", q.isNotBlank())
    }
}
