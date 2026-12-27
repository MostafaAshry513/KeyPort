package app.keyport.ide

/**
 * A fenced Markdown code block around selected text (or an empty block ready to type into).
 *
 * The body keeps its text exactly; one trailing newline is not doubled before the closing fence, so wrapping a
 * whole-line selection that includes its line break still reads as a normal block. An empty body is the open-and-
 * close skeleton ` ```\n\n``` ` with the caret placed on its empty middle line by the caller.
 */
object MdCodeBlock {
    fun wrap(body: String): String {
        val inner = if (body.endsWith("\n")) body.dropLast(1) else body
        return "```\n$inner\n```"
    }
}
