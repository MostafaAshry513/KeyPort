package app.keyport.ide

import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.widget.component.EditorAutoCompletion
import io.github.rosemoe.sora.widget.component.EditorCompletionAdapter
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * IS THE COMPLETION LIST IN THE ACCESSIBILITY TREE AT ALL, AND IN WHICH WINDOW?
 *
 * The question came from a measurement that could not answer it: on the device, with the popup up (popup-show showing=true
 * and no hide after it), `adb shell uiautomator dump` carried 17 non-empty text nodes and not one of them was the popup.
 * That dump reads the ACTIVE window - AOSP's uiautomator bridge asks for the root of the active window - and the completion
 * list is a separate, non-focusable PopupWindow (EditorPopupWindow:91 `new PopupWindow()`, shown with showAtLocation at
 * :252, and setFocusable is never called, which is what lets a person keep typing while the list is up). A non-focusable
 * popup window is never the active one, so that dump cannot carry the list whatever the list contains.
 *
 * Whether TalkBack can announce it is a different question, and it is the one this probe answers: UiAutomation.getWindows()
 * returns every window the app has, active or not, and each window's root can be walked for the list's own text. The rows
 * are real TextViews (DefaultCompletionLayout:93 builds an android.widget.ListView; DefaultCompletionItemAdapter sets
 * label and desc on default_completion_result_item), so if the panel window is in that list the label will be in its tree.
 *
 * IT DOES NOT DEPEND ON THE COMPLETION PIPELINE. No language server, no snippet, no typed prefix: the probe installs its
 * own two-item adapter on the editor's completion component and calls show(), which is the same door the app's Ctrl+Space
 * uses (MainActivity's SPACE-with-ctrl handler calls requireCompletion()). That way a green probe is about the window and
 * the accessibility tree, and a red one is not a slow pylsp or a missing snippet.
 *
 * WHAT EACH OUTCOME MEANS. Label found in a window whose active=false: the list is exposed to accessibility and only the
 * active-window dump cannot see it - the row is what has to change, not the product. Label found only in the active
 * window: same conclusion, different window. Label in no window: the list is genuinely invisible to a screen reader, and
 * the fix is to put it in the app's own window.
 *
 * The line printed on the way through is `KEYPORT-COMPLETION-A11Y:` followed by one block per window: type, active,
 * focused, package, the number of text nodes, whether the probe's own label was in it, and the first few texts. A row
 * reads that line whether the assertion passes or fails, so a red carries the window list that produced it.
 */
@RunWith(AndroidJUnit4::class)
class CompletionA11yProbeTest {

    private val labelOne = "a11y_probe_label_one"
    private val labelTwo = "a11y_probe_label_two"

    /** A two-item adapter whose rows are real TextViews, which is what the shipped adapter's rows are too. */
    private class ProbeAdapter(
        private val ctx: android.content.Context,
        private val rows: List<SimpleCompletionItem>,
    ) : EditorCompletionAdapter() {
        override fun getItemHeight(): Int = (40 * ctx.resources.displayMetrics.density).toInt()

        public override fun getView(position: Int, convertView: View?, parent: ViewGroup?, isCurrentCursorPosition: Boolean): View {
            val tv = (convertView as? TextView) ?: TextView(ctx)
            val item = getItem(position)
            tv.text = item?.label ?: ""
            tv.contentDescription = item?.desc ?: ""
            return tv
        }
    }

    private fun findEditor(v: View?): KpEditor? {
        if (v == null) return null
        if (v is KpEditor) return v
        if (v is ViewGroup) for (i in 0 until v.childCount) findEditor(v.getChildAt(i))?.let { return it }
        return null
    }

    /** Every non-empty text or description under this root, bounded so a runaway tree cannot hang the probe. */
    private fun textsUnder(root: AccessibilityNodeInfo): List<String> {
        val out = ArrayList<String>()
        val q = ArrayDeque<AccessibilityNodeInfo>()
        q.add(root)
        var seen = 0
        while (q.isNotEmpty() && seen < 600) {
            val n = q.removeLast()
            seen++
            val t = n.text?.toString() ?: n.contentDescription?.toString()
            if (!t.isNullOrBlank()) out.add(t.replace('\n', ' '))
            for (i in 0 until n.childCount) n.getChild(i)?.let { q.add(it) }
        }
        return out
    }

    @Test
    fun theCompletionListIsInSomeAccessibilityWindow() {
        ActivityScenario.launch(MainActivity::class.java).use { sc ->
            var ed: KpEditor? = null
            val findDeadline = SystemClock.uptimeMillis() + 15_000
            while (SystemClock.uptimeMillis() < findDeadline && ed == null) {
                sc.onActivity { a -> ed = findEditor(a.window.decorView) }
                if (ed == null) Thread.sleep(200)
            }
            val editor = ed ?: error("no KpEditor in the view tree, so the probe never reached the completion window")

            sc.onActivity {
                val comp = editor.getComponent(EditorAutoCompletion::class.java)
                // CompletionItem IS ABSTRACT IN THIS TREE (CompletionItem.java:48, one abstract method,
                // performCompletion at :159), so it cannot be constructed - the first cut of this probe tried and
                // :app:compileDebugAndroidTestKotlin refused it twice on this line. The tree's concrete class is
                // SimpleCompletionItem (SimpleCompletionItem.java:56, label, desc, prefixLength, commitText), which is
                // also what the app's own publishers build. An anonymous subclass would have had to implement
                // performCompletion, and the probe does not need a commit at all - it needs rows on screen.
                val rows = listOf(
                    SimpleCompletionItem(labelOne, "probe", 0, labelOne),
                    SimpleCompletionItem(labelTwo, "probe", 0, labelTwo),
                )
                val ad = ProbeAdapter(editor.context, rows)
                comp.setAdapter(ad)
                ad.attachValues(comp, rows)
                comp.show()
            }

            // show() posts the real window 70ms later on the editor's lifecycle handler, so wait for the window, not the call.
            var showing = false
            val showDeadline = SystemClock.uptimeMillis() + 5_000
            while (SystemClock.uptimeMillis() < showDeadline) {
                sc.onActivity { showing = editor.getComponent(EditorAutoCompletion::class.java).isShowing() }
                if (showing) break
                Thread.sleep(100)
            }
            assertTrue("the completion window never showed, so this probe measured nothing", showing)
            Thread.sleep(500)   // let the popup lay out its rows before the tree is read

            val ia = InstrumentationRegistry.getInstrumentation().uiAutomation
            val report = StringBuilder()
            var foundInAny = false
            var foundInPanel = false
            for (w in ia.windows) {
                val root = w.root ?: continue
                val texts = textsUnder(root)
                val hit = texts.any { it.contains(labelOne) }
                if (hit) {
                    foundInAny = true
                    if (!w.isActive) foundInPanel = true
                }
                report.append(" | type=").append(w.type)
                    .append(" active=").append(w.isActive)
                    .append(" focused=").append(w.isFocused)
                    .append(" pkg=").append(root.packageName)
                    .append(" texts=").append(texts.size)
                    .append(" probeLabel=").append(hit)
                    .append(" sample=").append(texts.take(6))
            }
            println("KEYPORT-COMPLETION-A11Y:$report")

            assertTrue(
                "the completion list's own label was in no accessibility window, so a screen reader has nothing to " +
                    "announce and the fix is to put the list in the app's window:$report",
                foundInAny
            )
            // Not an assertion: the line above already proves exposure. This one says which window carried it, because
            // "the active window" and "a panel window" lead to different row fixes.
            println("KEYPORT-COMPLETION-A11Y-WHERE: panelWindow=$foundInPanel")
        }
    }
}
