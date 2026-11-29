package app.keyport.ide

import android.app.Activity
import android.view.ViewGroup
import org.robolectric.Robolectric
import android.view.View
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w802dp-h360dp-land-xhdpi")
class EditorScreenshotTest {
    private val sample = (1..40).joinToString("\n") { i ->
        when {
            i % 8 == 1 -> "def func_$i(a, b):"
            i % 8 == 0 -> ""
            else -> "    value_$i = a + b * $i  # \u0645\u0631\u062d\u0628\u0627"
        }
    }

    private fun shoot(name: String, wPx: Int, hPx: Int, setup: (KpEditor) -> Unit = {}) {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(14f)
        ed.foldableProvider = { FoldRanges.byIndent(ed.text.toString().lines()) }
        ed.breakpointProvider = { setOf(2, 9) }
        setup(ed)
        act.setContentView(ed, ViewGroup.LayoutParams(wPx, hPx))
        ed.measure(View.MeasureSpec.makeMeasureSpec(wPx, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(hPx, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, wPx, hPx)
        ed.captureRoboImage("build/screenshots/$name.png")
    }

    @Test fun editorLandscape() = shoot("editor_landscape", 1604, 720) { it.setText(sample) }

    @Test fun editorLandscapeFolded() = shoot("editor_landscape_folded", 1604, 720) {
        it.setText(sample)
        (it.layout as FoldingLayout).fold(0, 6)
        (it.layout as FoldingLayout).fold(16, 22)
    }
}
