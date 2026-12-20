package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The terminal's glyph size, from the app's one text-size setting.
 *
 * The pane used to build its renderer at a hardcoded 14 and nothing ever changed it, so Ctrl+= made the editor bigger
 * and left the terminal alone. The decision is pure and tested here; the pane's use of it (rebuild, then re-report
 * cols and rows to the PTY) is what TERM-ZOOM measures on a device.
 */
class TerminalTextSizeTest {

    @Test fun anOrdinarySizeIsTheSize() {
        assertEquals(14, LocalShell.sizeSp(14f))
        assertEquals(20, LocalShell.sizeSp(20f))
    }

    @Test fun theClampIsTheSettingsOwnBounds() {
        // The editor and the terminal must not disagree about what a legal size is, so the bounds are Settings', not a
        // second pair of numbers written here.
        assertEquals(Settings.FONT_MIN.toInt(), LocalShell.sizeSp(Settings.FONT_MIN - 10f))
        assertEquals(Settings.FONT_MAX.toInt(), LocalShell.sizeSp(Settings.FONT_MAX + 10f))
        assertEquals(Settings.FONT_MIN.toInt(), LocalShell.sizeSp(-5f))
    }

    @Test fun aFractionRoundsRatherThanTruncating() {
        // 13.9 truncating to 13 would make a zoom of +1.5 land one point lower than the user asked for.
        assertEquals(14, LocalShell.sizeSp(13.9f))
        assertEquals(13, LocalShell.sizeSp(13.4f))
    }

    @Test fun anUnreadableSettingFallsBackToTheEditorsDefault() {
        assertEquals(14, LocalShell.sizeSp(Float.NaN))
    }

    @Test fun theFloorIsTheEditorsFloorAndNotZero() {
        // A settings file with a 0 or a fraction of a point is clamped to the editor's minimum, so a glyph size that
        // would draw nothing at all cannot reach the renderer.
        assertEquals(Settings.FONT_MIN.toInt(), LocalShell.sizeSp(0f))
        assertEquals(Settings.FONT_MIN.toInt(), LocalShell.sizeSp(0.4f))
    }
}
