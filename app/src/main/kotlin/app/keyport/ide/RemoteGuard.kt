package app.keyport.ide

/**
 * WHETHER AN UPLOAD MAY REPLACE THE COPY ON THE SERVER.
 *
 * The explicit Ctrl+S path has always asked this question inline: compare the stamp this tab recorded with the one the
 * server reports now, refuse once, and let the second Ctrl+S overwrite. An autosave has to ask it too - a save nobody
 * asked for must not be the thing that overwrites work done elsewhere - and the two callers want different answers in
 * the same state, which is why this is one function with a [strict] flag rather than two copies of an if:
 *
 *  - the user pressed Ctrl+S ([strict] false): an unknown stamp on either side refuses once and the next press
 *    overwrites. That is what the app did before this file existed, kept byte for byte so the rows on that path still
 *    assert what they asserted.
 *  - nobody pressed anything ([strict] true): an unknown stamp REFUSES. A guess on a network write is more expensive
 *    than a guess on a local one - the server copy is the only copy - so the wider answer is the safe one, and it is
 *    the only place where autosave is stricter than the hand.
 *
 * [armed] is the user's own "overwrite it" from a previous explicit refusal, and it wins either way. It is never set by
 * a refusal that nobody asked for: an armed autosave would turn the next timer tick into an overwrite of a file the
 * tab never read.
 *
 * The stamp is [RemoteFs.mtime]'s: the server's modification time with the file's size folded in, so a change within
 * the same second that changes the length still reads as a change. A stamp of 0 is "unknown", not "epoch": every
 * caller gets it from a stat that failed, and the difference between those two is the whole point of the unknown cases.
 */
object RemoteGuard {
    enum class Verdict { SAVE, REFUSE, UNVOUCHED }

    fun decide(recordedMtime: Long, currentMtime: Long, armed: Boolean, strict: Boolean): Verdict {
        if (armed) return Verdict.SAVE
        if (recordedMtime != 0L && currentMtime != 0L) {
            return if (recordedMtime == currentMtime) Verdict.SAVE else Verdict.REFUSE
        }
        if (recordedMtime == 0L && currentMtime == 0L) return if (strict) Verdict.UNVOUCHED else Verdict.SAVE
        // One side is unknown. The hand refuses and can be told to overwrite; a timer does not get to guess.
        return if (strict) Verdict.UNVOUCHED else Verdict.REFUSE
    }
}
