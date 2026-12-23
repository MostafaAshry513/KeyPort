package app.keyport.ide

import android.app.Activity
import android.view.KeyEvent
import android.view.inputmethod.EditorInfo
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Bracket helpers on the soft-keyboard text path (InputConnection) and the hardware key path (onKeyDown). */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xxhdpi")
class BracketImeTest {
    private fun build(initial: String): KpEditor {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText(initial); ed.setTextSize(14f)
        act.setContentView(ed, android.view.ViewGroup.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT, 900))
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(900, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 900)
        ed.requestFocus()
        val t0 = System.currentTimeMillis()
        while (!ed.isEditable && System.currentTimeMillis() - t0 < 3000) { org.robolectric.shadows.ShadowLooper.idleMainLooper(); Thread.sleep(10) }
        if (!ed.isEditable) ed.setLayoutBusy(false)
        return ed
    }

    @Test fun softOpenerClosesAndCaretIsInside() {
        val ed = build("")
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1)
        assertEquals("()", ed.text.toString())
        assertEquals(1, ed.cursor.left)
    }

    @Test fun softCloserTypesOver() {
        val ed = build("")
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1); ic.commitText("x", 1); ic.commitText(")", 1)
        assertEquals("(x)", ed.text.toString())
        assertEquals(3, ed.cursor.left)
    }

    @Test fun softQuoteTypesOverInsideTheString() {
        // The defect: the auto-inserted closing quote was typed over from inside the string, where the "do not pair in a
        // string" check stopped the skip, so the second quote was inserted as a literal. `print("A")` saved `print("A""`.
        val ed = build("")
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("\"", 1); ic.commitText("A", 1); ic.commitText("\"", 1)
        assertEquals("\"A\"", ed.text.toString())
        assertEquals(3, ed.cursor.left)
    }

    @Test fun softQuoteAwayFromThePairStillInserts() {
        // The control a naive skip breaks: with the caret past the closing quote there is nothing to skip, so the
        // character is a literal and the text grows.
        val ed = build("\"A\"")
        ed.setSelection(0, 3)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("\"", 1)
        assertEquals("\"A\"\"", ed.text.toString())
    }

    @Test fun softEmptyLiteralStaysEmpty() {
        val ed = build("")
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("\"", 1); ic.commitText("\"", 1)
        assertEquals("\"\"", ed.text.toString())
        assertEquals(2, ed.cursor.left)   // the second quote skipped over the closing one, so the caret is past it
    }

    @Test fun softBackspaceRemovesEmptyPair() {
        val ed = build("")
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("[", 1)
        ic.deleteSurroundingText(1, 0)
        assertEquals("", ed.text.toString())
    }

    @Test fun softSurroundWrapsSelection() {
        val ed = build("word")
        ed.setSelectionRegion(0, 0, 0, 4)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1)
        assertEquals("(word)", ed.text.toString())
        assertEquals(1, ed.cursor.left)
        assertEquals(5, ed.cursor.right)
    }

    @Test fun hardwareEnterBetweenBracesGivesThreeLines() {
        val ed = build("{}")
        ed.setSelection(0, 1)
        ed.onKeyDown(KeyEvent.KEYCODE_ENTER, KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ENTER))
        val lines = ed.text.toString().split("\n")
        assertEquals(3, lines.size)
        assertEquals("{", lines[0]); assertEquals("}", lines[2])
        assertEquals(IndentStyle.unit, lines[1])
        assertEquals(1, ed.cursor.leftLine)
    }

    @Test fun hardwareBackspaceRemovesPair() {
        val ed = build("a()b")
        ed.setSelection(0, 2)
        ed.onKeyDown(KeyEvent.KEYCODE_DEL, KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL))
        assertEquals("ab", ed.text.toString())
    }

    @Test fun toggleOffLeavesTextAlone() {
        val ed = build("")
        ed.autoBrackets = false
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1)
        assertEquals("(", ed.text.toString())
    }

    @Test fun bracketInsideStringIsNotPaired() {
        val ed = build("\"ab\"")
        ed.setSelection(0, 2)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1)
        assertEquals("\"a(b\"", ed.text.toString())
    }

    @Test fun multiCaretIsUntouched() {
        val ed = build("a\nb")
        ed.setSelection(0, 1); ed.addCaretLine(true)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1)
        assertEquals("a(\nb(", ed.text.toString())
    }

    @Test fun largeDocumentStillPairsAtTheCaret() {
        val big = "x = 1\n".repeat(60_000)   // 360k chars: only the lines around the caret are looked at
        val ed = build(big + "call ")
        val end = ed.text.length
        val p = ed.text.indexer.getCharPosition(end)
        ed.setSelection(p.line, p.column)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("(", 1); ic.commitText("a", 1); ic.commitText(")", 1)
        assertEquals("call (a)".replace("call (", "call ("), ed.text.toString().takeLast(8))
        ic.commitText("[", 1)
        ic.deleteSurroundingText(1, 0)
        assertEquals("call (a)", ed.text.toString().takeLast(8))
    }

    @Test fun controlCharacterCommitLeavesTheSelectionAlone() {
        val ed = build("a[b]c")
        ed.setSelectionRegion(0, 2, 0, 3)
        val ic = ed.onCreateInputConnection(EditorInfo())!!
        ic.commitText("\u001d", 1)
        assertEquals("a[b]c", ed.text.toString())
        assertEquals(2, ed.cursor.left); assertEquals(3, ed.cursor.right)
    }

    @Test fun hardwareLetterReplacesOneCharSelection() {
        val ed = build("a[b]c")
        ed.setSelectionRegion(0, 2, 0, 3)
        ed.onKeyDown(KeyEvent.KEYCODE_Z, KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_Z))
        assertEquals("a[z]c", ed.text.toString())
    }
}
