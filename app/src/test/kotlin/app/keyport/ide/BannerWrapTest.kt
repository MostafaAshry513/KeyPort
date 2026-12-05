package app.keyport.ide

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The all-files banner shows its whole sentence: laid out in the real composable at the real pane width, nothing overflows. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w360dp-h800dp-xhdpi")
class BannerWrapTest {
    @get:Rule val rule = createComposeRule()

    private fun layout(screenDp: Int, paneDp: Int, fontScale: Float): TextLayoutResult {
        var r: TextLayoutResult? = null
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(2f, fontScale)) {
                Box(Modifier.width(paneDp.dp)) { AllFilesBanner(screenDp, {}) { r = it } }
            }
        }
        rule.waitForIdle()
        return r!!
    }

    private fun assertWhole(r: TextLayoutResult, maxLines: Int) {
        assertFalse("overflow width", r.didOverflowWidth)
        val last = r.lineCount - 1
        assertFalse("last line ellipsized", r.isLineEllipsized(last))
        // maxLines clips without a mark, so also require that the laid-out lines reach the end of the sentence
        assertEquals("sentence cut after ${r.getLineEnd(last, false)} of ${AllFilesAccess.BANNER_TEXT.length} chars on ${r.lineCount} lines", AllFilesAccess.BANNER_TEXT.length, r.getLineEnd(last, false))
        assertTrue("lines ${r.lineCount} > $maxLines", r.lineCount <= maxLines)
        assertEquals(AllFilesAccess.BANNER_TEXT, r.layoutInput.text.text)
    }

    @Test fun phonePortraitShowsTheWholeSentenceAtFontScale1() = assertWhole(layout(360, 314, 1.0f), AllFilesAccess.bannerMaxLines(360))
    @Test fun phonePortraitShowsTheWholeSentenceAtFontScale1_3() = assertWhole(layout(360, 314, 1.3f), AllFilesAccess.bannerMaxLines(360))
    @Test fun narrowPhoneShowsTheWholeSentenceAtFontScale1_3() = assertWhole(layout(320, 274, 1.3f), AllFilesAccess.bannerMaxLines(320))
    @Config(sdk = [34], qualifiers = "w940dp-h420dp-xhdpi")
    @Test fun landscapeKeepsOneLine() {
        val r = layout(922, 640, 1.0f)
        assertEquals(1, AllFilesAccess.bannerMaxLines(922))
        assertWhole(r, 1)
        assertEquals(1, r.lineCount)
    }
}
