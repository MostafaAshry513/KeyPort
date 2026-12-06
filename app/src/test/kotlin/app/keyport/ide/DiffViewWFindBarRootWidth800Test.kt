package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * CONSTRAINT ARM, cell W. Disposable: thrown away after the arm. FindBarView - a flat static tree, no subcompose,\n * no scroll, no effect - wrapped in Box(Modifier.width(800.dp)). This is the cell that separates the wrapper from\n * the component: W and Z green with Y red is the wrapper; W green and Y and Z both red is the component.\n * Population: ChromeScreenshotTest + DiffViewEndFillTest + this class. Ref kp-constraint-w.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewWFindBarRootWidth800Test {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun findBarRootWidth800ReachesIdle() {
        rule.setContent { Box(Modifier.width(800.dp)) { FindBarView("foo", true, "1/2", false, false, null, true) } }
        rule.waitForIdle()
        rule.onNodeWithText("foo").assertIsDisplayed()
    }
}
