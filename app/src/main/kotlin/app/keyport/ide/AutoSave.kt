package app.keyport.ide

/**
 * AUTOSAVE AFTER A DELAY: the mode settings.json has always been able to name and nothing implemented.
 *
 * `AutosaveMode.AFTER_DELAY` has been parsed since F17 and `autosaveDelayMs` is clamped, stored and written back to
 * settings.json, but the activity kept one boolean and used it in exactly one place - the save when the app leaves the
 * foreground - so the delay was a setting with no reader and a reader still pressed Ctrl+S by hand after every edit.
 *
 * WHAT IS HERE IS THE RULE ONLY: when a write is owed, and which tab may receive it. The clock, the timer and the write
 * belong to the caller, so the rule can be asserted in a JVM test instead of argued from the activity.
 *
 * NOTHING HERE WRITES, AND THAT IS THE POINT. A delayed save goes through the same call Ctrl+S makes -
 * `write(doc, sync = false, auto = true)` - which asks [ExternalChange] whether the file still holds the bytes this tab
 * last saw or wrote. A file changed on disk under a waiting tab is therefore refused, said on the status line, and left
 * dirty with its text intact: autosave does not get to overwrite what it did not read.
 */
object AutoSave {
    /**
     * The delay a mode actually uses. [AutosaveMode.OFF] never saves and [AutosaveMode.ON_FOCUS_CHANGE] saves when the
     * app leaves the foreground, so neither has a delay of its own; only [AutosaveMode.AFTER_DELAY] does, and it is
     * held to the same bounds the settings store clamps it to.
     */
    fun delayFor(mode: AutosaveMode, delayMs: Int): Int =
        if (mode == AutosaveMode.AFTER_DELAY) delayMs.coerceIn(Settings.DELAY_MIN, Settings.DELAY_MAX) else 0

    /**
     * The moment the write owed for an edit at [lastEditAt] is due, or null when no edit is waiting. Every further edit
     * moves [lastEditAt] and so moves this, which is what makes a typed word one write at the end of it.
     */
    fun deadline(lastEditAt: Long?, delayMs: Int): Long? =
        lastEditAt?.let { it + delayMs.coerceIn(Settings.DELAY_MIN, Settings.DELAY_MAX) }

    /** True when the write owed for an edit at [lastEditAt] is due at [now]: the tab has been quiet for the whole delay. */
    fun due(lastEditAt: Long?, now: Long, delayMs: Int): Boolean {
        val at = deadline(lastEditAt, delayMs) ?: return false
        return now >= at
    }

    /**
     * WHICH TABS A DELAYED SAVE MAY WRITE: the three facts the background autosave has always used - dirty, a real file
     * behind the tab, and writable - and the two that would make a write wrong rather than useless: a clean tab, which
     * owes nothing, and a tab that saves through its own path (settings.json, keybindings.json, tasks.json), whose
     * Ctrl+S also applies the change and whose autosave would apply a half-typed file.
     */
    fun eligible(dirty: Boolean, hasFile: Boolean, writable: Boolean, ownSavePath: Boolean): Boolean =
        dirty && hasFile && writable && !ownSavePath
}
