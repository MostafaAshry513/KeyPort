package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.sp
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ChromeScreenshotTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    /** SBX: the producer records that it ran in this sandbox. Read by ZzzSandboxMarkerReadTest. */
    @Before fun markSandbox() { SandboxMarker.write("ChromeScreenshotTest") }
    private val rows = (1..14).map { "src/pkg/module_$it.py" }

    private fun palette(name: String, sel: Int) {
        rule.setContent { Box(Modifier.fillMaxSize().background(Color(0xFF1E1F22))) { PaletteView("> ", "mod", false, "", rows, sel) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
    }

    private fun welcome(name: String) {
        rule.setContent { Box(Modifier.fillMaxSize().background(Color(0xFF1E1F22))) { WelcomePanel(listOf("main.py", "utils.py", "notes.md")) } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
    }

    private fun status(name: String) {
        rule.setContent {
            Column(Modifier.fillMaxSize().background(Color(0xFF1E1F22))) {
                Text(StatusLine.text("Python", "12:4", "main > run", 0, false, false, false, null, "darcula"), color = Color(0xFFB0B3B8), fontSize = 11.sp)
            }
        }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/screenshots/$name.png")
    }

    @Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi") @Test fun palettePortrait() = palette("palette_portrait", 0)
    @Config(sdk = [34], qualifiers = "w802dp-h360dp-land-xhdpi") @Test fun paletteLandscape() = palette("palette_landscape", 0)
    @Config(sdk = [34], qualifiers = "w802dp-h360dp-land-xhdpi") @Test fun paletteLandscapeSel11() = palette("palette_landscape_sel11", 11)
    @Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi") @Test fun welcomePortrait() = welcome("welcome_portrait")
    @Config(sdk = [34], qualifiers = "w802dp-h360dp-land-xhdpi") @Test fun welcomeLandscape() = welcome("welcome_landscape")
    @Config(sdk = [34], qualifiers = "w802dp-h360dp-land-xhdpi") @Test fun statusLandscape() = status("status_landscape")
}
