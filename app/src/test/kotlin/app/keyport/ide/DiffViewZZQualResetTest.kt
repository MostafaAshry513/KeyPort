package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import org.junit.Assert.assertTrue
import org.junit.FixMethodOrder
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.MethodSorters
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * THE DECIDING PAIR. Same intact PaletteView, same guard, same class, same run - only the display configuration
 * differs, set explicitly per method so nothing from a previous class can leak into it.
 *
 *   zz1  w360dp-h640dp-port        - a portrait phone: maxHeight 640 >= 480 so topPad 48dp, maxWidth 360 < 600 so
 *                                    w = 344dp, maxH = 588dp. Expect IDLE if the configuration is the mechanism.
 *   zz2  w802dp-h360dp-land-xhdpi  - the qualifier paletteLandscape sets in ChromeScreenshotTest: maxWidth 802 >=
 *                                    600 so w = 560dp, maxHeight 360 < 480 so topPad 4dp and maxH = 352dp. Expect
 *                                    HANG if a leaked landscape configuration is the mechanism.
 *
 * If zz1 idles while zz2 hangs, then the poison is the display configuration rather than anything in PaletteView,
 * the S7/S8 failures are a harness bug (real, expensive, ours - not something a user can hit), and the fix belongs
 * in the test setup. If both hang, the configuration is not sufficient and the app-defect question stays open. If
 * both idle, the configuration is necessary and the leak alone explains the whole family.
 *
 * The class name sorts after DiffViewZScaffoldTest, so the scaffold class's control (a) is measured before any of
 * this, and this class cannot void that run.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class DiffViewZZQualResetTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun guard() {
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }

    @Test
    @Config(sdk = [34], qualifiers = "w360dp-h640dp-port")
    fun zz1PortraitPhoneReachesIdle() {
        println("ARM_QUAL zz1 qualifiers=" + RuntimeEnvironment.getQualifiers())
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        guard()
    }

    @Test
    @Config(sdk = [34], qualifiers = "w802dp-h360dp-land-xhdpi")
    fun zz2LandscapeLeakReachesIdle() {
        println("ARM_QUAL zz2 qualifiers=" + RuntimeEnvironment.getQualifiers())
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        guard()
    }
}
