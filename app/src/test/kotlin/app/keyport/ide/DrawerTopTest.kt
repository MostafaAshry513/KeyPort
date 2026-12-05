package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** The phone-width floating sidebar must start below the terminal header and banner, so neither is covered. */
class DrawerTopTest {
    @Test fun belowTheTerminalChromeWhenTheTerminalShows() {
        assertEquals(500, DrawerTop.px(false, 150, 200, 700, true, 200))
    }

    @Test fun belowTheTabStripWhenNoTerminalShows() {
        assertEquals(40, DrawerTop.px(false, 150, 240, 700, false, 200))
    }

    @Test fun terminalChromeAboveTheTabStripChangesNothing() {
        assertEquals(40, DrawerTop.px(false, 150, 240, 180, true, 200))
    }

    @Test fun zeroWhenSqueezed() {
        assertEquals(0, DrawerTop.px(true, 150, 200, 700, true, 200))
    }
}
