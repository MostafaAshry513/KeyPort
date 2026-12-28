package app.keyport.ide

/**
 * The effective settings as text, for a bug report or a note to a colleague.
 *
 * "What are your settings?" is the first question of every bug report about a font, an indent or an autosave, and on a
 * phone the answer means walking the settings page and retyping each row. This writes the values the app is actually
 * using - after clamping, so a hand-edited `tabSize: 99` shows what the editor really does - one `key: value` per line,
 * in the same names settings.json uses, so the answer can be pasted straight back into a settings file.
 *
 * The order is the order the settings page shows them, which is the order a reader will read them in, and booleans are
 * written as `true`/`false` because that is what the JSON wants, not as a tick.
 */
object SettingsText {
    fun format(s: Settings): String = listOf(
        "fontSize: " + trimNumber(s.fontSize),
        "tabSize: " + s.tabSize,
        "insertSpaces: " + s.insertSpaces,
        "theme: " + s.theme,
        "wordWrap: " + s.wordWrap,
        "autosave: " + s.autosave.name.lowercase(),
        "autosaveDelayMs: " + s.autosaveDelayMs,
        "showWelcome: " + s.showWelcome,
        "linkAccess: " + s.linkAccess,
        "renamePreview: " + s.renamePreview,
        "formatOnSave: " + s.formatOnSave,
    ).joinToString("\n")

    /** `14.0` is written `14`: a font size is a number a reader typed, not a float. */
    private fun trimNumber(v: Float): String =
        if (v == v.toInt().toFloat()) v.toInt().toString() else v.toString()
}
