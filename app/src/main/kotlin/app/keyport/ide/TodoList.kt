package app.keyport.ide

/**
 * Every TODO-style marker in a file, as one `path:line  text` line each, for a note or a commit message.
 *
 * THE LIST THE MARKERS ALREADY ARE. `Go: Next TODO` walks them one at a time; a reader who wants the whole set - to paste
 * into a task list, a review comment or a commit body - has to walk the file and copy each line by hand, on a phone, one
 * drag per marker. This is the same scan, collected.
 *
 * THE SHAPE IS THE ONE THE PROBLEMS LIST USES: `path:line  text`, so a reader who has the Problems panel's copy in their
 * fingers gets the same thing here, and a `path:line` is what an editor's jump-to-line field wants. The text is the
 * line's own text with its indentation trimmed - the marker is what identifies it, and the indentation of the line it
 * sits on is not part of the note.
 *
 * THE MARKER IS FOUND BY [TodoNav.markerIn], the same word-bounded rule the navigation uses, so `todoCount` is not a task
 * here either. A file with no marker answers null and the caller refuses instead of copying an empty clipboard.
 */
object TodoList {
    /** One `path:line  text` line per marker in [text], or null when there is none. */
    fun of(text: String, path: String): String? {
        if (text.isEmpty()) return null
        val out = ArrayList<String>()
        val lines = text.split("\n")
        for ((i, line) in lines.withIndex()) {
            if (TodoNav.markerIn(line) == null) continue
            out.add(path + ":" + (i + 1) + "  " + line.trim())
        }
        if (out.isEmpty()) return null
        return out.joinToString("\n")
    }
}
