package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The one place an export's notes are put together.
 *
 * The order is the assertion: what the document lost, then the images, then the links. A caller that assembles the list
 * itself cannot be caught by this test - but the call site no longer has to, which is the point of the object.
 */
class MdExportNotesTest {

    private fun images(embedded: Int, missing: List<String>) =
        MdExportImages.Result("", embedded, missing)

    private fun links(broken: List<String>, dangling: List<String>) =
        MdExportLinks.Result("", broken, 0, dangling)

    @Test fun everyListReachesTheResultInOrder() {
        val all = MdExportNotes.join(
            listOf("raw HTML in the source was escaped, not passed through"),
            images(2, listOf("a.png")),
            links(listOf("b.md"), listOf("#nowhere")),
        )
        // FIVE, because two embedded images produce two notes of their own: the size, and the one that could not be read.
        assertEquals(5, all.size)
        assertEquals("raw HTML in the source was escaped, not passed through", all[0])
        assertEquals(true, all[1].contains("embedded 2 images"))
        assertEquals(true, all[2].contains("a.png"))
        assertEquals(true, all[3].contains("b.md"))
        assertEquals(true, all[4].contains("#nowhere"))
    }

    @Test fun nothingToSayIsAnEmptyList() {
        assertEquals(emptyList<String>(), MdExportNotes.join(emptyList(), images(0, emptyList()), links(emptyList(), emptyList())))
    }

    @Test fun aDocumentWithNoBaseNotesStillCarriesTheImagesAndLinks() {
        val all = MdExportNotes.join(emptyList(), images(1, emptyList()), links(emptyList(), listOf("#x")))
        assertEquals(2, all.size)
        assertEquals(true, all[0].contains("embedded 1 image"))
        assertEquals(true, all[1].contains("#x"))
    }
}
