package app.keyport.ide

import org.junit.Assert.*
import org.junit.Test

class EditOpsTest {
    @Test fun sortAscending() = assertEquals(listOf("a", "b", "c"), EditOps.sortBlock(listOf("c", "a", "b"), false))
    @Test fun sortDescending() = assertEquals(listOf("c", "b", "a"), EditOps.sortBlock(listOf("c", "a", "b"), true))
    @Test fun sortKeepsAlreadySortedEqual() { val l = listOf("a", "b"); assertEquals(l, EditOps.sortBlock(l, false)) }

    /**
     * A CASE TRANSFORM IS TWO THINGS A SCREEN CANNOT SHOW: the text it writes, and the undo step it does not open
     * when the text is already in that case. changeCase had neither on its level - only sortBlock did - so a change
     * that made Ctrl+Shift+U rewrite an uppercase selection would have passed every row in the matrix.
     */
    @Test fun recaseTransformsBothWays() {
        assertEquals("HELLO", EditOps.recase("hello", true))
        assertEquals("hello", EditOps.recase("HELLO", false))
        assertEquals("mixed case", EditOps.recase("mIXED cASE", false))
    }

    @Test fun recaseThatChangesNothingIsNull() {
        assertNull("already uppercase: writing it again would open an undo step for no change", EditOps.recase("HELLO", true))
        assertNull("already lowercase", EditOps.recase("hello", false))
        assertNull("no letters at all", EditOps.recase("123 !?", true))
        assertNull("empty selection", EditOps.recase("", true))
    }

    /**
     * THE SAME KEY MUST NOT PRODUCE A DIFFERENT LETTER ON A TURKISH PHONE. uppercase() without an argument is
     * Locale.ROOT; uppercase(Locale.getDefault()) is not, and under tr-TR it maps i to a dotted capital I, which
     * turns an identifier into one that no longer matches itself. This test moves the default locale on purpose.
     */
    @Test fun recaseIsLocaleInvariant() {
        val before = java.util.Locale.getDefault()
        try {
            java.util.Locale.setDefault(java.util.Locale.forLanguageTag("tr-TR"))
            assertEquals("I", EditOps.recase("i", true))
            assertEquals("i", EditOps.recase("I", false))
        } finally {
            java.util.Locale.setDefault(before)
        }
    }

    @Test fun recaseEndColumnFollowsTheLastLine() {
        assertEquals(9, EditOps.recaseEndColumn(1, 4, 1, "HELLO"))
        assertEquals("across lines the caret lands at the end of the last line, not past it",
            1, EditOps.recaseEndColumn(0, 3, 2, "ABC\nDE\nF"))
    }
}
