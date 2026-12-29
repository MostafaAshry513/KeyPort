package app.keyport.ide

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE APPLY HALF OF TWO `MainActivity` HANDLERS, THROUGH THE ACTIVITY.
 *
 * `SpaceCollapseTest` and `EdgeTrimTest` pin the RULES; these two handlers had no test at all, so nothing checked that they
 * replace the range they mean to. The handlers are private methods on the activity, so the test reaches them by name — and
 * reaches the editor through `ed1`, which is a real field, because `editor` is a COMPUTED property with no backing field
 * (the previous round learned that the hard way and recorded it).
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MainActivityBlockOpsTest {
    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun activity(): MainActivity =
        Robolectric.buildActivity(MainActivity::class.java, Intent()).setup().get()

    private fun ed(a: MainActivity): KpEditor = field(a, "ed1") as KpEditor

    private fun call(a: MainActivity, name: String) {
        val m = a.javaClass.getDeclaredMethod(name)
        m.isAccessible = true
        m.invoke(a)
    }

    @Test fun theRunOfSpacesCollapses() {
        val a = activity()
        ed(a).setText("a    b   c")
        call(a, "collapseSpaces")
        assertEquals("a b c", ed(a).text.toString())
    }

    @Test fun aTabIsNotASpaceAndSurvives() {
        // THE RULE IS "RUNS OF SPACES", not "runs of whitespace": a tab is indentation and collapsing it would change the
        // file's shape. The first version of this test expected the tab to go and the implementation was right.
        val a = activity()
        ed(a).setText("a  b\t\tc")
        call(a, "collapseSpaces")
        assertEquals("a b\t\tc", ed(a).text.toString())
    }

    @Test fun aDocumentWithNothingToCollapseIsLeftAlone() {
        val a = activity()
        ed(a).setText("a b c")
        call(a, "collapseSpaces")
        assertEquals("a b c", ed(a).text.toString())
    }

    @Test fun theBlankLinesAtTheEdgesGo() {
        val a = activity()
        ed(a).setText("\n\na\nb\n\n")
        call(a, "trimEdgeBlankLines")
        assertEquals("a\nb", ed(a).text.toString())
    }

    @Test fun theSelectionIsTheScopeForTheSpaceCollapse() {
        val a = activity()
        val e = ed(a)
        e.setText("a    b cd")
        // Only the first six characters are in scope, so the second run of spaces stays.
        e.setSelectionRegion(0, 0, 0, 6)
        call(a, "collapseSpaces")
        assertEquals("a b cd", e.text.toString())
        assertTrue("the collapsed range is left selected", e.cursor.isSelected)
    }
}
