package app.keyport.ide

/**
 * EVERYTHING AN EXPORTED FILE CANNOT CARRY, IN ONE LIST.
 *
 * Three passes each learn something the reader needs to know: [MdHtml] that raw HTML in the source was escaped and that
 * relative targets depend on where the file lands, [MdExportImages] how much went inside the file and which pictures could
 * not be read, [MdExportLinks] which links will not resolve. Each returns its own notes, and until now the joining was
 * written by hand at one call site - four `+` operators in a row.
 *
 * THAT IS THE KIND OF LINE A FOURTH CALLER FORGETS. The export path and the copy path both go through the one helper
 * today, which is why nothing is broken; the next caller that assembles an export itself would have to remember all four
 * lists, and the failure would be silent - a file written with no note saying an image is missing, which is exactly the
 * file that looks fine.
 *
 * So the join is a function with a test, and the order is fixed here rather than at each call site: what the document
 * lost first, then what the images did, then the links.
 */
object MdExportNotes {

    fun join(base: List<String>, images: MdExportImages.Result, links: MdExportLinks.Result): List<String> {
        val all = ArrayList<String>(base.size + 3)
        all.addAll(base)
        all.addAll(images.notes)
        all.addAll(links.notes)
        all.addAll(links.danglingNotes)
        return all
    }
}
