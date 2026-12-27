package app.keyport.ide

/**
 * Removing ANSI/VT escape sequences from text pasted out of a terminal - the colour codes, cursor moves, OSC titles
 * and charset switches that turn a copied log into `[31mERROR[0m` in a note or issue.
 *
 * Only escapes are removed; the printable text, newlines, tabs and spaces are untouched. The grammar is the standard
 * one for the forms terminals emit most: CSI (`ESC [ ... final`), OSC (`ESC ] ... BEL or ST`), two-character Fe
 * escapes (`ESC @`..`ESC _`), charset selection (`ESC ( B` / `ESC ) 0`), and RIS (`ESC c`). Anything else is left as
 * text rather than guessed at, so a lone ESC is not silently eaten.
 */
object AnsiText {
    private val ANSI = Regex(
        "\u001B\\[[0-?]*[ -/]*[@-~]" +
            "|\u001B\\][^\u0007\u001B]*(?:\u0007|\u001B\\\\)" +
            "|\u001B[()][0-2A-Za-z0-9]" +
            "|\u001Bc" +
            "|\u001B[@-Z\\\\-_]",
    )

    /** The text without escape sequences, and how many sequences were removed. */
    fun strip(text: String): Pair<String, Int> {
        var n = 0
        val out = ANSI.replace(text) { n++; "" }
        return out to n
    }
}
