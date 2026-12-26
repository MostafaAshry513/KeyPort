package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The editor owns the keyboard only when nothing is drawn over it.
 *
 * The case that failed on the device is the second one: the focus state said EDITOR and the editor had Android focus
 * while the Settings page covered the window, and the keys went nowhere. A rule that answers true there is the lie the
 * device run recorded.
 */
class FocusOwnershipTest {
    @Test fun theEditorOwnsTheKeyboardWhenItIsFocusedAndNothingCoversIt() {
        assertTrue(FocusOwnership.editorOwns(focusIsEditor = true, settingsOpen = false))
    }

    @Test fun aFullScreenSettingsPageTakesTheKeyboardFromTheEditor() {
        assertFalse(FocusOwnership.editorOwns(focusIsEditor = true, settingsOpen = true))
    }

    @Test fun aSurfaceThatIsNotFocusedNeverOwnsTheKeyboard() {
        assertFalse(FocusOwnership.editorOwns(focusIsEditor = false, settingsOpen = false))
        assertFalse(FocusOwnership.editorOwns(focusIsEditor = false, settingsOpen = true))
    }

    @Test fun theTerminalAnswersTheSameRule() {
        assertTrue(FocusOwnership.terminalOwns(focusIsTerminal = true, settingsOpen = false))
        assertFalse(FocusOwnership.terminalOwns(focusIsTerminal = true, settingsOpen = true))
        assertFalse(FocusOwnership.terminalOwns(focusIsTerminal = false, settingsOpen = false))
    }
}
