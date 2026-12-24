package io.github.rosemoe.sora.widget.component

import app.keyport.ide.KpRobolectricRunner
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/**
 * A publish from a request that is no longer the live one must not touch the completion window (ACCEPT-PY-COUNT, run
 * 51477668323).
 *
 * The callback that publishes a list is posted to the editor's handler, so it can run after a newer request has replaced
 * the one it was created for; and hide() cancels the running request by nulling `completionThread`, so a publish can
 * arrive with no request behind it at all. In that run the callback for an earlier request read the newer request's list
 * - still empty, its eleven items pending - and took the empty-list branch, whose hide() cancelled the request that was
 * 15 ms from publishing: `py-complete jedi items=11 prefix='A' ms=42` at 25.446,
 * `popup-hide-notshowing reason=empty-list` at 25.460, `fallback=exception:CompletionCancelledException ...
 * at=CompletionPublisher:278 prefix='A' ms=57` at 25.461. Tab then met an empty adapter and indented four spaces.
 *
 * `EditorAutoCompletion.publishIsCurrent` is that decision on its own, and these are its four cases.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class PublishCurrentTest {

    /**
     * THE PUBLISH AT 25.460. Its request had already been replaced, so it is not the list on screen whatever it holds,
     * and the empty-list branch it took cancelled a request that was still producing items.
     */
    @Test
    fun aPublishFromAReplacedRequestDoesNotApply() {
        assertFalse(
            "run 51477668323: the empty publish at 25.460 was for an earlier request than the window was on",
            EditorAutoCompletion.publishIsCurrent(1L, 2L, true),
        )
    }

    /**
     * hide() cancels the running request and nulls the thread, so a publish that arrives afterwards has no request
     * behind it and must not put a list on screen or take the window down.
     */
    @Test
    fun aPublishWithNoThreadBehindItDoesNotApply() {
        assertFalse(EditorAutoCompletion.publishIsCurrent(2L, 2L, false))
    }

    /** The live request's own publish, which is the one that has to reach the window. */
    @Test
    fun theLiveRequestsPublishApplies() {
        assertTrue(EditorAutoCompletion.publishIsCurrent(2L, 2L, true))
    }

    /**
     * The request that replaced the other one is live by agreeing with the window, not by being the later number: two
     * stamps and a live thread are the whole condition.
     */
    @Test
    fun theReplacementRequestsOwnPublishApplies() {
        assertTrue(EditorAutoCompletion.publishIsCurrent(3L, 3L, true))
    }
}
