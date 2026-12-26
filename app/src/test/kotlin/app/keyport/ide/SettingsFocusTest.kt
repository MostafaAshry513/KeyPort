package app.keyport.ide

import androidx.compose.runtime.MutableState
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The state claim the device run caught: with the Settings page covering the window the app reported `edFocus=true` and
 * dropped every key. This asserts the claim itself - the editor must not hold the keyboard while the page is up - so it
 * fails on the tree that shipped that lie rather than only on the dropped character, which is the symptom.
 *
 * The rule behind it is FocusOwnership.editorOwns, and FocusOwnershipTest asserts the rule on the JVM. This one asserts
 * that the activity actually applies it: the page clears the editor's focus when it appears.
 */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class SettingsFocusTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    @Test fun theEditorDoesNotHoldTheKeyboardUnderTheSettingsPage() {
        val a = rule.activity
        rule.waitForIdle()
        val ed = field(a, "ed1") as? android.view.View
        assertNotNull("the editor view exists", ed)
        rule.runOnUiThread { ed!!.requestFocus() }
        rule.waitForIdle()
        assertTrue("the editor holds the keyboard before the page opens", ed!!.hasFocus())
        @Suppress("UNCHECKED_CAST")
        val open = field(a, "showSettingsUi\$delegate") as MutableState<Boolean>
        rule.runOnUiThread { open.value = true }
        rule.waitForIdle()
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        assertFalse("the editor must not claim the keyboard under the Settings page", ed.hasFocus())
    }
}
