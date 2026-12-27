package app.keyport.ide

/**
 * The rule behind File: Close Other Tabs and File: Close All Tabs - which tabs go, in what order, and when the command
 * has to warn first. A device row can see the strip afterwards; it cannot see why an index was chosen, and a wrong index
 * closes the wrong tab.
 *
 * WHY ORDER MATTERS. The tabs are a list, so removing a lower index shifts everything above it: closing 1 then 3 removes
 * the tab that was at 3 only if nothing was removed below it. [victims] therefore returns the indices DESCENDING, which
 * is the only order in which every index still names the tab it was computed for.
 *
 * WHY THE WARNING IS A STEP AND NOT A TOAST. A bulk close can discard several buffers at once, and the closed-tab stack
 * (ClosedTabs) only holds ten. So the command arms once: the first run says how many tabs and how many of them are
 * modified, the second one closes. [step] decides which of the three things happens, and the arm is the caller's to keep
 * valid - it dies with any edit since the warning, the same rule Revert.stillArmed applies to a revert.
 */
object TabClose {
    enum class Step { NOTHING, WARN, CLOSE }

    /** The indices to close, descending, for a strip of [total] tabs with [active] in front. */
    fun victims(total: Int, active: Int, keepActive: Boolean): List<Int> {
        if (total <= 0) return emptyList()
        val all = (0 until total).toList()
        val keep = if (keepActive && active in 0 until total) setOf(active) else emptySet()
        return all.filter { it !in keep }.sortedDescending()
    }

    /**
     * The indices to close for File: Close Tabs to the Right / to the Left - the tabs strictly on that side of the
     * active one, descending so each index still names its own tab while the strip shifts. The active tab itself is
     * never a victim, and an out-of-range active is clamped to a real tab.
     */
    fun sideVictims(total: Int, active: Int, right: Boolean): List<Int> {
        if (total <= 0) return emptyList()
        val a = active.coerceIn(0, total - 1)
        return (if (right) (a + 1 until total) else (0 until a)).toList().sortedDescending()
    }

    /**
     * The indices to close for File: Close Saved Tabs - every tab whose buffer has no unsaved changes, descending so
     * each index still names its own tab while the strip shifts under it. A modified tab is never in this list; that
     * is the whole promise of the command, and it needs no warning because nothing in it can discard a buffer.
     */
    fun savedVictims(dirty: List<Boolean>): List<Int> = dirty.indices.filter { !dirty[it] }.sortedDescending()

    /** Nothing to close, a warning because modified tabs are in the way, or close now. */
    fun step(toClose: Int, dirtyAmong: Int, armed: Boolean): Step = when {
        toClose <= 0 -> Step.NOTHING
        dirtyAmong > 0 && !armed -> Step.WARN
        else -> Step.CLOSE
    }

    /**
     * Whether an arm taken at [armedEdits] still describes the strip in front of the user. DELEGATED, not reimplemented:
     * a revert's arm and this one die by the same rule - any edit since the warning voids it - and two copies of that
     * rule would be two answers to "is this still armed".
     */
    fun stillArmed(armedEdits: Int, editsNow: Int): Boolean = Revert.stillArmed(armedEdits, editsNow)

    /**
     * Whether the app needs a tab put back after a close-all. Close All on the last tab must leave something usable:
     * the editor refuses typing with no document behind it (closeActive's deliberate state for Ctrl+W), and a command
     * that ends there leaves the user on a dead screen having to remember Ctrl+N. So the command opens one fresh tab,
     * and this is the tested rule that says when.
     */
    fun reseed(remaining: Int): Boolean = remaining <= 0

    /**
     * What the warning says. It names the count of tabs and of modified ones, and it names the way back - Ctrl+Shift+T
     * restores closed tabs from the stack - because a user told only "run again to discard" has no reason to believe the
     * work is recoverable.
     */
    fun warning(toClose: Int, dirtyAmong: Int): String =
        "Closing $toClose tab${if (toClose == 1) "" else "s"}, $dirtyAmong with unsaved changes. Run it again to close; Ctrl+Shift+T restores them."
}
