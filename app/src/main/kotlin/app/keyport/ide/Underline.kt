package app.keyport.ide

/**
 * A rule the width of a line, for the separator under a title.
 *
 * `Title` followed by `=====` is a setext heading in Markdown and a plain separator in a note, and either way the width
 * has to match the title or it looks like a mistake. Counting characters by eye on a phone is not a thing anyone can do,
 * so this counts them: the rule is as wide as the line's VISIBLE text (trailing spaces are not part of a title) and is
 * refused for a blank line, where there is nothing to underline.
 *
 * The character is the caller's: `=` for a setext heading, `-` for a separator that is not a heading.
 */
object Underline {
    fun rule(line: String, ch: Char = '='): String? {
        val body = line.trimEnd()
        if (body.isEmpty()) return null
        return ch.toString().repeat(body.length)
    }
}
