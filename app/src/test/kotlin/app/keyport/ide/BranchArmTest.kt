package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The arm a branch delete carries.
 *
 * The rule under test is the one that makes a second press mean "yes, delete the commits you just listed": the arm
 * describes a branch AND the commits the warning named, so a branch that moved since the warning is not the branch the
 * user agreed to delete. Without this, a warning shown about two commits would authorise `-D` on a branch that has
 * grown five more since - which is the shape of every "it deleted more than I thought" report.
 */
class BranchArmTest {

    private val warned = listOf("a1b2c3d one", "e4f5a6b two")

    @Test
    fun theSameBranchWithTheSameCommitsStillHolds() {
        val arm = BranchArm()
        arm.arm("feature", warned)
        assertTrue(arm.holds("feature", warned))
    }

    @Test
    fun anotherBranchDoesNotHold() {
        val arm = BranchArm()
        arm.arm("feature", warned)
        assertFalse(arm.holds("other", warned))
    }

    @Test
    fun aBranchThatGainedACommitDoesNotHold() {
        val arm = BranchArm()
        arm.arm("feature", warned)
        assertFalse(arm.holds("feature", warned + "c7d8e9f three"))
    }

    @Test
    fun aBranchWhoseCommitsChangedDoesNotHold() {
        val arm = BranchArm()
        arm.arm("feature", warned)
        assertFalse(arm.holds("feature", listOf("a1b2c3d one rewritten", "e4f5a6b two")))
    }

    @Test
    fun aClearedArmHoldsNothing() {
        val arm = BranchArm()
        arm.arm("feature", warned)
        arm.clear()
        assertFalse(arm.holds("feature", warned))
    }

    @Test
    fun anArmNeverTakenHoldsNothing() {
        assertFalse(BranchArm().holds("feature", emptyList()))
    }
}
