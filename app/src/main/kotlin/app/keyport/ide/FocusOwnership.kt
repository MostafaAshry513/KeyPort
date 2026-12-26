package app.keyport.ide

/**
 * Who owns the keyboard while the Settings page is up.
 *
 * WHY THIS EXISTS AS A FUNCTION. On 584e5f39, with the Settings page open and covering the window, a device run read
 * `code=45 action=0/1 focus=EDITOR edFocus=true` and the character never reached the document - and Ctrl+J read the
 * same `focus=EDITOR` twice and opened nothing. The app was claiming the editor owned the keyboard while it was
 * dropping every key: every routing decision made on that state was made on a lie, and the QA row that should have
 * caught it could not, because the lines it reads are identical whether the key was typed or discarded.
 *
 * The rule is one sentence: a full-screen page that covers the editor owns the keyboard, and the editor owns it only
 * when it is the focused surface AND nothing is drawn over it. The Settings page is that page; the terminal already
 * answers the same question this way for itself (`ownsFocus = focus == TERMINAL && !showSettingsUi`), so this is the
 * editor's half of a rule the app had only written once.
 */
object FocusOwnership {
    /** The editor takes keystrokes only when it is the focused surface and no full-screen page covers it. */
    fun editorOwns(focusIsEditor: Boolean, settingsOpen: Boolean): Boolean = focusIsEditor && !settingsOpen

    /** The terminal's half of the same rule, kept here so both surfaces answer it in one place. */
    fun terminalOwns(focusIsTerminal: Boolean, settingsOpen: Boolean): Boolean = focusIsTerminal && !settingsOpen
}
