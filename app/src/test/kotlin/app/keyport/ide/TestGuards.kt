package app.keyport.ide

import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import org.junit.Assert.assertTrue

/**
 * The row-height guard, one copy for every cell that measures a palette row.
 *
 * It lives here instead of inside a test class so the rung class, the pre-pair class and the s-arm class provably
 * assert the same thing: the node exists, its height is read in dp, and the message carries the number, so a cell
 * that mis-measures reports its height instead of only failing. The threshold is 30.dp as it has been since
 * 47643786764; it is not relaxed here and no cell overrides it.
 *
 * tagGuard is for a composition whose rows carry the guard's own testTag (the rungs, the s-arm). textGuard is for a
 * composition whose rows are the product's own - the intact PaletteView has no testTag on its rows (Chrome.kt:164-175
 * carries clickable, onSizeChanged, background and padding and no tag), so the tagged guard cannot run there and the
 * same 30.dp assertion is made against the row text.
 */
internal fun tagGuard(nodes: SemanticsNodeInteractionsProvider) {
    val h = nodes.onNodeWithTag("palette-row-0").getBoundsInRoot().height
    assertTrue("tagged row h=$h", h >= 30.dp)
}

internal fun textGuard(nodes: SemanticsNodeInteractionsProvider) {
    val h = nodes.onNodeWithText("alpha").getBoundsInRoot().height
    assertTrue("row h=$h", h >= 30.dp)
}
