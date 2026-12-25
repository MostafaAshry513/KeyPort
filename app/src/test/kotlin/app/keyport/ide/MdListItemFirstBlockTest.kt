package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** What a list item draws when its first block is not a paragraph. */
class MdListItemFirstBlockTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)
    private fun kinds(src: String) = items(src).map { it::class.simpleName }

    @Test fun aHeadingUnderAListItemDoesNotDrawAnEmptyBullet() {
        val got = items("- Title\n  =====\n- next\n")
        assertEquals(listOf("Heading", "Bullet"), kinds("- Title\n  =====\n- next\n"))
        assertEquals("Title", MdFind.plain(got.first()))
        assertEquals("the heading is indented under the item", 1, got.first().depth)
    }

    @Test fun aCodeBlockFirstStillShowsTheMarker() {
        // a code block does not say "this is a list item" by itself, so the marker row stays
        val got = items("- ```\n  code\n  ```\n")
        assertEquals(listOf("Bullet", "Code"), kinds("- ```\n  code\n  ```\n"))
        assertEquals("\u2022 ", MdFind.plain(got.first()))
    }

    @Test fun ordinaryItemsAreUnchanged() {
        assertEquals(listOf("Bullet", "Bullet"), kinds("- one\n- two\n"))
        assertEquals("\u2022 one", MdFind.plain(items("- one\n- two\n").first()))
        assertTrue(kinds("1. a\n2. b\n").all { it == "Bullet" })
    }

    @Test fun taskItemsAreUnchanged() {
        assertEquals(listOf("Checkbox"), kinds("- [x] done\n"))
    }
}
