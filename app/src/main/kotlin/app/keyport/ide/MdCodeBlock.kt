package app.keyport.ide

/**
 * A fenced Markdown code block around selected text (or an empty block ready to type into).
 *
 * The body keeps its text exactly; one trailing newline is not doubled before the closing fence, so wrapping a
 * whole-line selection that includes its line break still reads as a normal block. An empty body is the open-and-
 * close skeleton ` ```\n\n``` ` with the caret placed on its empty middle line by the caller.
 */
object MdCodeBlock {
    fun wrap(body: String, language: String = ""): String {
        val inner = if (body.endsWith("\n")) body.dropLast(1) else body
        return "```" + infoString(language) + "\n$inner\n```"
    }

    /**
     * The language tag that follows the opening fence, or "" for a plain fence.
     *
     * THE TAG IS SANITISED, NOT TRUSTED: it is a single word on the fence line, so everything after the first
     * whitespace is dropped, backticks are removed (a backtick would close the fence), and what is left must look like a
     * language name - letters, digits and `+`, `#`, `-`, `_`, `.`. `Python`, ` python ` and a tag with a trailing
     * newline all answer `python`; `c++` and `objective-c` survive; anything else answers "" and the caller gets a
     * plain fence rather than a block that renders as broken text.
     */
    fun infoString(language: String): String {
        val word = language.trim().substringBefore(' ').substringBefore('\t').substringBefore('\n')
        val clean = word.replace("`", "").filter { it.isLetterOrDigit() || it in "+#-_." }
        // Lower case because that is what every fence in the wild uses and what the highlighter's table is keyed by;
        // `Python` and `python` are the same language and should not produce two different fences.
        return clean.lowercase()
    }
}
