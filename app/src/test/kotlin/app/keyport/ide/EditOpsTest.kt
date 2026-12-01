package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class EditOpsTest {
    @Test fun sortAscending() = assertEquals(listOf("a", "b", "c"), EditOps.sortBlock(listOf("c", "a", "b"), false))
    @Test fun sortDescending() = assertEquals(listOf("c", "b", "a"), EditOps.sortBlock(listOf("c", "a", "b"), true))
    @Test fun sortKeepsAlreadySortedEqual() { val l = listOf("a", "b"); assertEquals(l, EditOps.sortBlock(l, false)) }
}
