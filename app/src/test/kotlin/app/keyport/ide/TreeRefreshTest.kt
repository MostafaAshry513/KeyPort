package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Which git commands refresh the tree, and what an old listing says.
 *
 * The control matters more than the positives here: a rule that refreshes on everything would pass every "this refreshes"
 * case and spend a round trip on `git log`. So the commands that change the index or the history and not the file set are
 * asserted NOT to refresh, in the same test.
 */
class TreeRefreshTest {
    @Test fun theCommandsThatCanAddOrRemoveFilesRefresh() {
        for (t in listOf("Pull", "checkout main", "checkout --track origin/x", "Stash pop", "stash apply",
                         "Undo last commit", "Discard file.kt")) {
            assertTrue("'$t' can change which files exist", TreeRefresh.afterGit(t))
        }
    }

    /** The control: everything that cannot change which files exist stays cheap. */
    @Test fun theRestDoNotRefresh() {
        for (t in listOf("Log", "Diff", "Fetch", "Push", "Stage all", "Unstage all", "Commit", "Commit staged",
                         "Stash list", "show 1a2b3c", "New branch name")) {
            assertFalse("'$t' cannot change which files exist", TreeRefresh.afterGit(t))
        }
    }

    @Test fun aListingWithNoTimeSaysNothing() {
        assertEquals("", TreeRefresh.ageLabel(0L, 1_000_000L))
        assertEquals("", TreeRefresh.ageLabel(-1L, 1_000_000L))
    }

    @Test fun theAgeReadsInTheUnitsAPersonUses() {
        val t0 = 1_700_000_000_000L
        assertEquals("  listed just now", TreeRefresh.ageLabel(t0, t0 + 5_000L))
        assertEquals("  listed just now", TreeRefresh.ageLabel(t0, t0 + 59_000L))
        assertEquals("  listed 1m ago", TreeRefresh.ageLabel(t0, t0 + 61_000L))
        assertEquals("  listed 59m ago", TreeRefresh.ageLabel(t0, t0 + 59 * 60_000L))
        assertEquals("  listed 2h ago", TreeRefresh.ageLabel(t0, t0 + 2 * 3600_000L + 5_000L))
    }

    /** A clock that goes backwards (a device time change) must not read as a listing from the future. */
    @Test fun aClockThatWentBackwardsReadsAsJustNow() {
        val t0 = 1_700_000_000_000L
        assertEquals("  listed just now", TreeRefresh.ageLabel(t0, t0 - 60_000L))
    }
}
