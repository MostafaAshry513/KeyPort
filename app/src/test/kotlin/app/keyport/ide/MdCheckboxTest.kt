package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A task-list item is a checkbox, not a bullet whose marker is the literal string "[x] ".
 *
 * The nesting case is here on purpose: a checkbox item used to hang its child list with the same depth rule as
 * any other bullet, and a row written for the checkbox would not look for a change in that. If the box changes
 * how a nested list sits, that is a regression in something that already worked.
 */
class MdCheckboxTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src))

    @Test fun aTaskItemIsACheckboxCarryingItsState() {
        val it = items("- [ ] todo\n- [x] done\n")
        assertEquals(2, it.size)
        assertTrue("first is a checkbox, got ${it[0]}", it[0] is MdItem.Checkbox)
        assertFalse((it[0] as MdItem.Checkbox).checked)
        assertEquals("todo", (it[0] as MdItem.Checkbox).pieces.joinToString("") { p -> p.text })
        assertTrue((it[1] as MdItem.Checkbox).checked)
        assertEquals("done", (it[1] as MdItem.Checkbox).pieces.joinToString("") { p -> p.text })
    }

    @Test fun theLiteralMarkerIsGone() {
        val it = items("- [ ] todo")
        assertTrue("no bullet carries '[ ] ' any more: $it", it.none { b -> b is MdItem.Bullet && b.marker.contains("[") })
        assertTrue(it.none { b -> b is MdItem.Bullet && b.marker.contains("]") })
    }

    @Test fun anUppercaseXIsCheckedToo() {
        assertTrue((items("- [X] done")[0] as MdItem.Checkbox).checked)
    }

    @Test fun aPlainItemIsStillABullet() {
        val it = items("- plain")
        assertTrue(it[0] is MdItem.Bullet)
        assertEquals("\u2022 ", (it[0] as MdItem.Bullet).marker)
    }

    @Test fun anOrderedListIsUnchanged() {
        val it = items("1. one\n2. two")
        assertEquals(listOf("1. ", "2. "), it.filterIsInstance<MdItem.Bullet>().map { b -> b.marker })
    }

    @Test fun aNestedListUnderACheckboxHangsOneLevelDeeper() {
        val it = items("- [ ] parent\n    - child\n")
        val box = it.filterIsInstance<MdItem.Checkbox>().firstOrNull()
        assertTrue("the parent is a checkbox: $it", box != null)
        val child = it.filterIsInstance<MdItem.Bullet>().firstOrNull()
        assertTrue("the child is a bullet: $it", child != null)
        assertEquals("the child sits one level deeper than its parent", box!!.depth + 1, child!!.depth)
    }

    @Test fun aTaskItemWithNoTextIsStillACheckbox() {
        val it = items("- [ ]")
        assertTrue("got $it", it[0] is MdItem.Checkbox)
        assertTrue((it[0] as MdItem.Checkbox).pieces.isEmpty())
    }
}
