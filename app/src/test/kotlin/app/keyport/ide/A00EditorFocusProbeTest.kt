package app.keyport.ide

import android.app.Activity
import android.os.Looper
import android.os.Message
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.FixMethodOrder
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.MethodSorters
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowPausedLooper
import java.lang.reflect.Field

/**
 * The focus probe. Three things a test can build that might leave work on the main queue forever, each in its own
 * method, each followed by the same measurement: compose one Text and wait for idle.
 *
 * It sorts first in the class order on purpose. At position 65 of run 47667996041 the looper probe walked the queue
 * and found it empty, so nothing is inherited from an earlier class: whatever poisons a class is armed by that
 * class's own tests. Putting this first means a hang here cannot be blamed on any other class in the JVM.
 *
 * a - a KpEditor focused, which is when sora's CursorBlink arms: CodeEditor.onFocusChanged sets
 *     cursorBlink.valid = period > 0 and posts it, CursorBlink.run() re-posts itself every period, and only focus
 *     loss or detach cancels it. The handler behind it is EditorHandler, an object extending Handler(getMainLooper()).
 * b - the same editor focused and then blurred, which cancels the chain. If a hangs and b idles, the chain is the
 *     carrier and the fix is visible in the same run.
 * c - a TerminalPane built exactly as S7Test builds it. This one is here because S7Test never constructs a
 *     KpEditor at all: its tests use TerminalPane, LocalShell, HotStore and EncodingTools. So if the cursor blink
 *     is the carrier, it cannot be the carrier for S7Test, and the terminal is the S7-shaped candidate.
 *
 * Every method prints the blink state and the queue state before and after its action, because a pass from a probe
 * whose chain never armed would prove nothing: if period is 0 in this configuration, the chain never starts and the
 * pass has to be read as "not applicable" rather than "exonerated".
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class A00EditorFocusProbeTest {

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun a_editorFocusedThenWait() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText("x = 1"); ed.setTextSize(14f)
        act.setContentView(ed)
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 1080, 600)
        say("a", "beforeFocus", ed)
        ed.requestFocus()
        say("a", "afterFocus", ed)
        composeAndWait("a")
    }

    @Test
    fun b_editorFocusedThenBlurredThenWait() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act)
        ed.setText("x = 1"); ed.setTextSize(14f)
        act.setContentView(ed)
        ed.measure(
            View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(600, View.MeasureSpec.EXACTLY),
        )
        ed.layout(0, 0, 1080, 600)
        ed.requestFocus()
        say("b", "afterFocus", ed)
        ed.clearFocus()
        say("b", "afterClearFocus", ed)
        composeAndWait("b")
    }

    @Test
    fun c_terminalPaneThenWait() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val tp = TerminalPane(act, SshVault(act))
        val col = LinearLayout(act)
        col.addView(tp, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 700))
        act.setContentView(col)
        col.measure(
            View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(700, View.MeasureSpec.EXACTLY),
        )
        col.layout(0, 0, 1080, 700)
        say("c", "afterTerminalPane", null)
        composeAndWait("c")
    }

    private fun composeAndWait(tag: String) {
        val started = System.currentTimeMillis()
        println("KPPROBE[focus] $tag composingOneText")
        rule.setContent { BasicText("kp-probe") }
        rule.waitForIdle()
        println("KPPROBE[focus] $tag idled=true ms=${System.currentTimeMillis() - started}")
        say(tag, "afterWaitForIdle", null)
    }

    private fun say(tag: String, phase: String, ed: KpEditor?) {
        val blink = if (ed == null) "editor=none" else blinkState(ed)
        println("KPPROBE[focus] $tag $phase $blink ${queueState()}")
    }

    /** The chain's own state, read reflectively: CursorBlink is package-private and period has no accessor. */
    private fun blinkState(ed: KpEditor): String {
        val cbField = field(ed.javaClass, "cursorBlink") ?: return "cursorBlink=FIELD-NOT-FOUND"
        val cb = runCatching { cbField.get(ed) }.getOrNull() ?: return "cursorBlink=null"
        val valid = runCatching { field(cb.javaClass, "valid")?.get(cb) }.getOrNull()
        val period = runCatching { field(cb.javaClass, "period")?.get(cb) }.getOrNull()
        return "cursorBlink.valid=$valid period=$period attached=${ed.isAttachedToWindow} focused=${ed.hasFocus()}"
    }

    private fun queueState(): String {
        val shadow = shadowOf(Looper.getMainLooper()) as ShadowPausedLooper
        return "pending=${pendingCount()} idle=${shadow.isIdle} nextTask=${shadow.nextScheduledTaskTime}"
    }

    /** Counts the messages sitting on the main queue, through the same field the looper probe walks. */
    private fun pendingCount(): String {
        val queue = Looper.getMainLooper().queue
        val f = field(queue.javaClass, "mMessages") ?: return "UNAVAILABLE"
        var m = runCatching { f.get(queue) as? Message }.getOrNull()
        var n = 0
        val next = runCatching { field(Message::class.java, "next") }.getOrNull()
        while (m != null && n < 2000) {
            n++
            m = next?.let { runCatching { it.get(m) as? Message }.getOrNull() }
        }
        return n.toString()
    }

    private fun field(start: Class<*>?, name: String): Field? {
        var c = start
        while (c != null) {
            try {
                val f = c.getDeclaredField(name)
                f.isAccessible = true
                return f
            } catch (e: NoSuchFieldException) {
                c = c.superclass
            }
        }
        return null
    }
}
