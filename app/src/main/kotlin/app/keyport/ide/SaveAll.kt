package app.keyport.ide

/**
 * The rule behind File: Save All, and the line it reports with - the two parts a device row cannot pin exactly.
 *
 * WHY THE RULE IS A FUNCTION. save() is a one-tab command (MainActivity.save takes `docs.getOrNull(active)`), and the
 * only thing that saves a tab nobody is looking at is autosave on a focus change, which skips remote tabs, read-only
 * tabs and unwritable ones without saying so. Save All has to walk the tabs and decide for each one, and that decision
 * is where a wrong answer is expensive: saving a tab that should have been skipped overwrites a file, and skipping one
 * that should have been saved loses work while telling the user everything was fine.
 *
 * NOTHING IS EVER NAMED HERE. A dirty buffer with no path and no remote path cannot be saved by this command - it needs
 * Save As, and Save All must not trigger a picker for it or invent a name: a save-all that quietly names files is worse
 * than one that says it could not. That tab is skipped as [Plan.NO_NAME] and the summary says "no name yet".
 *
 * THE REMOTE CHECK IS THE CALLER'S, AND ITS REASON IS ITS OWN. A remote tab may only be saved through the same server
 * mtime check save() uses; when the file changed underneath, the tab is [Plan.REMOTE_CHANGED] and is not submitted.
 * Save All must never be the way a stale overwrite happens, so that reason is reported like any other skip.
 *
 * THE SKIPS ARE COUNTED BY KIND, NOT LISTED. On a phone the summary has to be readable at a glance - "Saving 5;
 * skipped 2: 1 read-only, 1 remote changed" - while the per-tab detail goes to the log.
 */
object SaveAll {
    enum class Plan { SAVE, UNCHANGED, NO_NAME, READ_ONLY, UNWRITABLE, REMOTE_CHANGED }

    /** What Save All does with one tab, from what the tab itself knows. [hasPath] is a local uri or a remote path. */
    fun plan(dirty: Boolean, hasPath: Boolean, readOnly: Boolean, noWrite: Boolean): Plan = when {
        !dirty -> Plan.UNCHANGED
        readOnly -> Plan.READ_ONLY
        !hasPath -> Plan.NO_NAME
        noWrite -> Plan.UNWRITABLE
        else -> Plan.SAVE
    }

    /** How many tabs a run of plans will submit, and the skips it will report. */
    fun count(plans: List<Plan>): Pair<Int, List<Plan>> {
        val saving = plans.count { it == Plan.SAVE }
        val skipped = plans.filter { it != Plan.SAVE && it != Plan.UNCHANGED }
        return saving to skipped
    }

    /** The words the summary uses for a reason. One place, so the toast and the log cannot drift apart. */
    fun reason(p: Plan): String = when (p) {
        Plan.NO_NAME -> "no name yet"
        Plan.READ_ONLY -> "read-only"
        Plan.UNWRITABLE -> "no write access"
        Plan.REMOTE_CHANGED -> "remote changed"
        Plan.SAVE -> "saving"
        Plan.UNCHANGED -> "unchanged"
    }

    /**
     * The one line the command shows. It says "Saving", not "Saved": both the local write and the remote upload post
     * their work to a thread, so a summary written here cannot claim the bytes landed - and a write that fails after
     * this line is shown surfaces through the save path's own toast and log, not through a claim made here.
     */
    fun summary(saving: Int, skipped: List<Plan>): String {
        val byKind = skipped.groupingBy { reason(it) }.eachCount()
        val why = byKind.entries.joinToString(", ") { (r, n) -> if (n == 1) "1 $r" else "$n $r" }
        return when {
            saving == 0 && skipped.isEmpty() -> "Nothing to save"
            saving == 0 -> "Nothing saved: $why"
            skipped.isEmpty() -> "Saving $saving tab${if (saving == 1) "" else "s"}"
            else -> "Saving $saving tab${if (saving == 1) "" else "s"}; skipped ${skipped.size}: $why"
        }
    }
}
