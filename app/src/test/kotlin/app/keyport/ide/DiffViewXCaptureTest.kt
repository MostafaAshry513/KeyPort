package app.keyport.ide

import android.app.Activity
import android.view.View
import android.view.ViewGroup
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * CAPT: captures WITHOUT composing. No compose rule, no setContent - it builds a KpEditor on a Robolectric Activity
 * the way RtlScreenshotTest does and captures it seven times.
 *
 * The population column that separates the one-failure cell from the seven-failure full suite is capture calls: three
 * call sites in every filtered red arm against ten in the full suite. The rule-holder count does not separate them -
 * it is three before the subject in both k17 (one failure) and the full suite (seven), and kp-pop-a measured that
 * lever directly at one failure. So this class varies captures alone, in the slot after DiffViewEndFillTest and
 * before S7Test, with no rule and no composition of its own.
 *
 * Seven captures, one call site: the derived column counts call SITES, so it reads one for this class while the arm
 * performs seven captures. Both numbers are in the branch's idle_bisect_classes.txt.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h800dp-xhdpi")
class DiffViewXCaptureTest {
    @Test fun capturesSevenFramesWithoutComposing() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        FoldingLayout.install(ed)
        ed.primaryPane = true
        ed.setTextSize(15f)
        ed.setText((1..40).joinToString("\n") { "line %03d".format(it) })
        act.setContentView(ed, ViewGroup.LayoutParams(822, 1600))
        ed.measure(View.MeasureSpec.makeMeasureSpec(822, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(1600, View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 822, 1600)
        for (i in 0 until 7) ed.captureRoboImage("build/screenshots/capt_$i.png")
        println("CAPTURES=7 call_sites=1 compose_rule=none")
    }
}
