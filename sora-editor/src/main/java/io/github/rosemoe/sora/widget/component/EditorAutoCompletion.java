/*
 *    sora-editor - the awesome code editor for Android
 *    https://github.com/Rosemoe/sora-editor
 *    Copyright (C) 2020-2024  Rosemoe
 *
 *     This library is free software; you can redistribute it and/or
 *     modify it under the terms of the GNU Lesser General Public
 *     License as published by the Free Software Foundation; either
 *     version 2.1 of the License, or (at your option) any later version.
 *
 *     This library is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 *     Lesser General Public License for more details.
 *
 *     You should have received a copy of the GNU Lesser General Public
 *     License along with this library; if not, write to the Free Software
 *     Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301
 *     USA
 *
 *     Please contact Rosemoe by email 2073412493@qq.com if you need
 *     additional information or have any questions
 */
package io.github.rosemoe.sora.widget.component;

import android.content.Context;
import android.os.Bundle;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.lang.ref.WeakReference;
import java.util.Collection;
import java.util.List;

import io.github.rosemoe.sora.event.ClickEvent;
import io.github.rosemoe.sora.event.ColorSchemeUpdateEvent;
import io.github.rosemoe.sora.event.ContentChangeEvent;
import io.github.rosemoe.sora.event.EditorFocusChangeEvent;
import io.github.rosemoe.sora.event.EditorFormatEvent;
import io.github.rosemoe.sora.event.EditorKeyEvent;
import io.github.rosemoe.sora.event.EditorLanguageChangeEvent;
import io.github.rosemoe.sora.event.EditorReleaseEvent;
import io.github.rosemoe.sora.event.Event;
import io.github.rosemoe.sora.event.EventManager;
import io.github.rosemoe.sora.event.ScrollEvent;
import io.github.rosemoe.sora.event.SelectionChangeEvent;
import io.github.rosemoe.sora.event.SnippetEvent;
import io.github.rosemoe.sora.event.Unsubscribe;
import io.github.rosemoe.sora.lang.Language;
import io.github.rosemoe.sora.lang.completion.Comparators;
import io.github.rosemoe.sora.lang.completion.CompletionCancelledException;
import io.github.rosemoe.sora.lang.completion.CompletionItem;
import io.github.rosemoe.sora.lang.completion.CompletionPublisher;
import io.github.rosemoe.sora.lang.styling.StylesUtils;
import io.github.rosemoe.sora.text.CharPosition;
import io.github.rosemoe.sora.text.ContentReference;
import io.github.rosemoe.sora.text.Cursor;
import io.github.rosemoe.sora.text.TextReference;
import io.github.rosemoe.sora.util.KeyboardUtils;
import io.github.rosemoe.sora.widget.CodeEditor;
import io.github.rosemoe.sora.widget.base.EditorPopupWindow;
import io.github.rosemoe.sora.widget.schemes.EditorColorScheme;
import kotlin.jvm.functions.Function1;

/**
 * Auto complete window for editing code quicker
 *
 * @author Rosemoe
 */
public class EditorAutoCompletion extends EditorPopupWindow implements EditorBuiltinComponent {

    /**
     * Adjust the completion window's position scheme according to the device's screen size.
     */
    public static final int WINDOW_POS_MODE_AUTO = 0;
    /**
     * Completion window always follow the cursor
     */
    public static final int WINDOW_POS_MODE_FOLLOW_CURSOR_ALWAYS = 1;
    /**
     * Completion window always stay at the bottom of view and occupies the
     * horizontal viewport
     */
    public static final int WINDOW_POS_MODE_FULL_WIDTH_ALWAYS = 2;

    private final static long SHOW_PROGRESS_BAR_DELAY = 50;
    private final CodeEditor editor;
    protected boolean cancelShowUp = false;
    protected long requestTime;
    /** How many times each reason has dismissed a window that was NOT showing: the count that replaces the old dedupe. */
    private final java.util.HashMap<String, Integer> hideCountHidden = new java.util.HashMap<>();
    protected int maxHeight;
    protected CompletionThread completionThread;
    protected CompletionPublisher publisher;
    protected WeakReference<List<CompletionItem>> lastAttachedItems;
    protected int currentSelection = -1;
    protected EditorCompletionAdapter adapter;
    protected CompletionLayout layout;
    protected EventManager eventManager;
    private int completionWndPosMode = WINDOW_POS_MODE_AUTO;
    private CharPosition previousSelection;
    private long requestShow = 0;
    private long requestHide = -1;
    /**
     * The completion a throttled keystroke deferred, if any. Held so that a later keystroke, a dismissal or a commit can
     * take it back: a request that fires after the user has moved on would put a list up under text it does not match.
     */
    private Runnable pendingCompletion;
    private boolean flippedAbove = false;
    /** Last popup-pos line written, so the placement log fires on a placement change and not on every frame. */
    private String lastPosLog = "";
    /** How many dismissals have been logged, so a row can tell a second identical hide from no second hide. */
    private int hideCount = 0;
    /**
     * The app's own vertical facts, written beside the placement line. The editor knows where its caret row is; only
     * the app knows where the keyboard starts. Null until the app sets it, and the line then says nothing about them.
     */
    public interface Geometry {
        String extra();
    }
    private Geometry geometry;
    public void setGeometry(Geometry g) {
        this.geometry = g;
    }
    private boolean enabled = true;
    private boolean loading = false;
    private boolean highlightMatchedLabel = true;

    /**
     * Create a panel instance for the given editor
     *
     * @param editor Target editor
     */
    public EditorAutoCompletion(@NonNull CodeEditor editor) {
        // SHOW_OUTSIDE_VIEW_ALLOWED: the flipped window must be allowed to extend above the editor's
        // top edge. Landscape with the soft keyboard up leaves ~4-5 editor rows, and two completion
        // rows can never fit above the caret inside the editor - the window has to draw over the tab
        // strip (QA: "popup not clipped by the tab strip"). Placement math below still keeps the bottom
        // edge flush with the caret row top and clamps the height to the space up to the window top.
        super(editor, FEATURE_HIDE_WHEN_FAST_SCROLL | FEATURE_SHOW_OUTSIDE_VIEW_ALLOWED);
        this.editor = editor;
        adapter = new DefaultCompletionItemAdapter();
        setLayout(new DefaultCompletionLayout());
        eventManager = editor.createSubEventManager();
        eventManager.subscribeEvent(ColorSchemeUpdateEvent.class, this::onColorSchemeUpdate);
        eventManager.subscribeEvent(ContentChangeEvent.class, this::onContentChange);
        eventManager.subscribeEvent(ScrollEvent.class, this::onEditorScroll);
        eventManager.subscribeEvent(EditorKeyEvent.class, this::onKeyEvent);
        eventManager.subscribeEvent(SelectionChangeEvent.class, this::onSelectionChange);
        eventManager.subscribeEvent(EditorReleaseEvent.class, (event, unsubscribe) -> setEnabled(false));
        subscribeEventForHide(EditorFormatEvent.class, EditorFormatEvent::isSuccess);
        subscribeEventForHide(ClickEvent.class, null);
        subscribeEventForHide(EditorLanguageChangeEvent.class, null);
        subscribeEventForHide(EditorFocusChangeEvent.class, e -> !e.isGainFocus());
        subscribeEventForHide(SnippetEvent.class, e -> e.getAction() == SnippetEvent.ACTION_SHIFT);
    }

    protected <T extends Event> void subscribeEventForHide(Class<T> clazz, Function1<T, Boolean> predicate) {
        eventManager.subscribeEvent(clazz, (event, unsubscribe) -> {
            if (predicate == null || predicate.invoke(event)) {
                hide("event-" + clazz.getSimpleName());
            }
        });
    }

    protected void onColorSchemeUpdate(@NonNull ColorSchemeUpdateEvent event, @NonNull Unsubscribe unsubscribe) {
        applyColorScheme();
    }

    protected void onContentChange(@NonNull ContentChangeEvent event, @NonNull Unsubscribe unsubscribe) {
        if (event.isCausedByUndoManager() || !isEnabled()
                || event.getAction() == ContentChangeEvent.ACTION_SET_NEW_TEXT) {
            hide("content-reset");
            return;
        }
        var start = event.getChangeStart();
        var end = event.getChangeEnd();
        var needCompletion = false;
        switch (event.getAction()) {
            case ContentChangeEvent.ACTION_INSERT -> {
                if ((!editor.hasComposingText() || editor.getProps().autoCompletionOnComposing) && end.column != 0 && start.line == end.line) {
                    needCompletion = true;
                } else {
                    hide("content-insert-skip");
                }
                // A HIDDEN WINDOW HAS NOTHING TO PLACE. This call ran on every inserted character whether or not the
                // list was on screen, and updateCompletionWindowPosition publishes a popup-pos line for it - carrying
                // the previous list's adapter count (items=17 in run ci4-6bb9's ACCEPT-PY-MEMBER-DOT window) while
                // the popup was hidden, so a row counting `popup-pos ... items>=1` as "a list is up" read a dismissed
                // list as on screen. When a request does return items the publish callback places the window itself
                // before showing it, so a hidden window loses nothing by being left alone here. Held by the JVM test
                // CompletionHiddenPlacementTest.
                if (isShowing()) {
                    updateCompletionWindowPosition(true);
                }
            }
            case ContentChangeEvent.ACTION_DELETE -> {
                if (!editor.hasComposingText() && isShowing()) {
                    if (start.line != end.line || start.column != end.column - 1) {
                        hide("content-delete");
                    } else {
                        needCompletion = true;
                        updateCompletionWindowPosition();
                    }
                }
            }
        }
        if (needCompletion) {
            requireCompletion();
        }
    }

    protected void onSelectionChange(@NonNull SelectionChangeEvent event, @NonNull Unsubscribe unsubscribe) {
        if (event.isSelected() || event.getCause() == SelectionChangeEvent.CAUSE_IME
                || event.getCause() == SelectionChangeEvent.CAUSE_SELECTION_HANDLE || event.getCause() == SelectionChangeEvent.CAUSE_TAP
                || event.getCause() == SelectionChangeEvent.CAUSE_SEARCH || event.getCause() == SelectionChangeEvent.CAUSE_UNKNOWN) {
            hide("selection-" + event.getCause());
            return;
        }
        if (previousSelection == null) {
            previousSelection = event.getLeft().fromThis();
            return;
        }
        if (event.getCause() == SelectionChangeEvent.CAUSE_KEYBOARD_OR_CODE) {
            if (previousSelection.line != event.getLeft().line) {
                hide("selection-line");
                return;
            }
            if (isShowing() && Math.abs(previousSelection.column - event.getLeft().column) <= 1) {
                if (event.getLeft().column > 0)
                    requireCompletion();
                else
                    hide("selection-col0");
            }
        }
    }

    protected void onEditorScroll(@NonNull ScrollEvent event, @NonNull Unsubscribe unsubscribe) {
        if (event.getCause() == ScrollEvent.CAUSE_USER_DRAG) {
            // KeyPort: only re-anchor a window that is open. With no window the call below used to run its
            // "scroll the caret row back into view" branch on every drag step and snapped the editor back to
            // the caret row (the fling rebound to the caret line, probe runs 47335976944/47336949604).
            if (isShowing()) {
                updateCompletionWindowPosition(false);
            }
        } else if (event.getCause() == ScrollEvent.CAUSE_USER_FLING) {
            float minVe = editor.getDpUnit() * 2000;
            float velocityX = event.getFlingVelocityX(), velocityY = event.getFlingVelocityY();
            if (Math.abs(velocityX) >= minVe || Math.abs(velocityY) >= minVe) {
                hide("scroll-fling");
            }
        }
    }

    protected void onKeyEvent(@NonNull EditorKeyEvent event, @NonNull Unsubscribe unsubscribe) {
        if (event.getEventType() == EditorKeyEvent.Type.DOWN && !event.isAltPressed()
                && !event.isCtrlPressed() && !event.isShiftPressed() && isShowing()) {
            switch (event.getKeyCode()) {
                case KeyEvent.KEYCODE_DPAD_UP -> {
                    moveUp();
                    event.markAsConsumed();
                }
                case KeyEvent.KEYCODE_DPAD_DOWN -> {
                    moveDown();
                    event.markAsConsumed();
                }
                case KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_PAGE_UP -> hide("key-page");
                case KeyEvent.KEYCODE_TAB -> {
                    if (currentSelection == -1) {
                        moveDown();
                    }
                    if (select()) {
                        event.markAsConsumed();
                    }
                }
                case KeyEvent.KEYCODE_ENTER -> {
                    if (currentSelection == -1 && editor.getProps().selectCompletionItemOnEnterForSoftKbd) {
                        moveDown();
                    }
                    if (select()) {
                        event.markAsConsumed();
                    }
                }
            }
        }
    }

    /**
     * Update the position of completion window
     */
    public void updateCompletionWindowPosition() {
        updateCompletionWindowPosition(true);
    }

    /**
     * Apply new position of auto-completion window
     *
     * @param scrollEditor Scroll the editor if there is no enough space to display the window
     */
    public void updateCompletionWindowPosition(boolean scrollEditor) {
        // A PLACEMENT NEEDS A LAYOUT, AND THIS ONE IS NULL WHILE IT IS BEING REPLACED. CodeEditor.setLayoutFactory
        // (CodeEditor.java:1714) sets `layout = null` and only then rebuilds it, and updateCursorAnchor() below asks the
        // layout for the caret row - so a content change or a publish callback that lands inside that window threw
        // NullPointerException ("this.layout is null") from a placement that is only a diagnostic. Report
        // 2026-12-26-584e5f3 names the same dereference reached through KpCompletionWindow's geometry
        // (KpCompletionWindow.kt:34, the getCharLayoutOffset call). Nothing to place without a layout: the next publish
        // places the window once the layout exists. Held by CompletionNoLayoutTest.
        if (editor.getLayout() == null) {
            return;
        }
        var dp = editor.getDpUnit();
        var cursor = editor.getCursor();
        float panelX = editor.updateCursorAnchor() + dp * 20;
        var rowHeight = editor.getRowHeight();
        float[] rightLayoutOffset = editor.getLayout().getCharLayoutOffset(cursor.getRightLine(), cursor.getRightColumn());
        float panelY = rightLayoutOffset[0] - editor.getOffsetY() + rowHeight / 2f;
        float restY = editor.getHeight() - panelY;
        if (restY > dp * 200) {
            restY = dp * 200;
        } else if (restY < dp * 100 && scrollEditor) {
            float offset = 0;
            while (restY < dp * 100 && editor.getOffsetY() + offset + rowHeight <= editor.getScrollMaxY()) {
                restY += rowHeight;
                panelY -= rowHeight;
                offset += rowHeight;
            }
            editor.getScroller().startScroll(editor.getOffsetX(), editor.getOffsetY(), 0, (int) offset, 0);
        }
        // No room below the caret and the editor cannot scroll further (e.g. end of file with the soft
        // keyboard up): flip the window above the caret row. The window never covers the caret row, its
        // height is clamped to the space above, and at least two rows must fit or the window stays hidden.
        // Placement is recomputed on every update, so the window flips back below as soon as there is room.
        flippedAbove = false;
        // The caret row TOP: rightLayoutOffset[0] is the row bottom (LineBreakLayout.getCharLayoutOffset)
        // and panelY sits another half row lower, so panelY - rowHeight lands mid-row and the flipped
        // window overlaps the caret row (frames of run 47180530136). The bottom edge must be flush
        // with the caret row top (QA).
        float aboveY = rightLayoutOffset[0] - editor.getOffsetY() - rowHeight;
        // Space above the caret the window may really use: the rows above it inside the editor PLUS the
        // chrome above the editor (tab strip / toolbar) up to the top of the app window. Landscape with
        // the IME up shows ~4-5 editor rows, so editor-internal space alone can never hold two rows and
        // the window died in the empty-rect guard (run 47185274531 land frame: no popup at all).
        int[] locBuf = new int[2];
        editor.getLocationInWindow(locBuf);
        // The app window is edge-to-edge, so the window top is the physical screen top: never let the
        // window reach under the status bar icons (QA side-effect check).
        int statusBar = 0;
        var rootInsets = editor.getRootWindowInsets();
        if (rootInsets != null) {
            statusBar = rootInsets.getSystemWindowInsetTop();
        }
        float avail = aboveY + Math.max(0, locBuf[1] - statusBar);
        if (restY < dp * 100 && aboveY > restY) {
            float curH = getHeight() > 0 ? getHeight() : dp * 200;
            // maxH is about the space above only: clamping it by the current (stale) height shrinks the
            // next list to the previous one's height - a narrowed 1-item list made the following full
            // list render a single row (run 47180530136). The anchor still uses the real height (curH)
            // so the bottom edge stays flush; the publisher's re-anchor lands the final value after
            // setSize.
            float maxH = Math.min(dp * 200, avail);
            float winH = Math.min(curH, maxH);
            // The minimum is about the space above, not the list height: flip whenever the whole list
            // fits above, or at least two rows do. Judging by list height un-flips a narrowed 1-item
            // list on the re-anchor call and the window dies in the empty-rect guard below (QA).
            // TWO ROWS, COUNTED IN ROWS. This floor was dp * 96, which is a fixed dp and not the editor's own row: with
            // the keyboard up in landscape the rows are ~48px while dp * 96 is ~264px, so the gate demanded five and a
            // half rows where its own comment says two, refused a flip that had room, and left restY negative - measured
            // as a completion window shown with h=-24 (invisible, showing=true) on run 51905569094.
            if (avail >= curH || avail >= rowHeight * 2) {
                flippedAbove = true;
                restY = maxH;
                panelY = aboveY - winH;
            }
        }
        if (!flippedAbove && aboveY < 0) {
            // The caret row is scrolled (partly) above the viewport: a below-caret window anchored to
            // it would start above the editor's top edge and draw over the tab strip (run 47189600960
            // side-below-land). Only the flipped-above placement may cross the editor top (QA), so
            // scroll the caret row back into view and anchor the window right below it.
            if (!scrollEditor) {
                // KeyPort: this call may not move the editor (drag, re-anchor). The caret row is off screen, so
                // the window has no place to anchor: close it instead of dragging the editor back.
                if (isShowing()) {
                    hide("no-anchor");
                }
                return;
            }
            int dy = (int) Math.max(aboveY, -editor.getOffsetY());
            editor.getScroller().startScroll(editor.getOffsetX(), editor.getOffsetY(), 0, dy, 0);
            panelY = aboveY - dy + rowHeight * 1.5f;
            restY = Math.min(editor.getHeight() - panelY, dp * 200);
        }
        int width;
        if ((editor.getWidth() < 500 * dp && completionWndPosMode == WINDOW_POS_MODE_AUTO) || completionWndPosMode == WINDOW_POS_MODE_FULL_WIDTH_ALWAYS) {
            // center mode
            width = editor.getWidth() * 7 / 8;
            panelX = editor.getWidth() / 8f / 2f;
        } else {
            // follow cursor mode
            width = (int) Math.min(300 * dp, editor.getWidth() / 2f);
        }
        int height = getHeight();
        // SHOW_OUTSIDE_VIEW_ALLOWED skips sora's horizontal clamp: keep the window fully on screen
        // horizontally in code (follow-cursor mode near the right edge would otherwise overflow).
        // Both sides keep a 4dp inset: at 0 the card sat flush with the screen edge in landscape and read
        // as cut off (frame side-right-land.png of run 47250352681, card right edge at x=2398 of 2400).
        int rawPanelX = (int) panelX;
        float edgeInset = dp * 4;
        panelX = Math.max(edgeInset, Math.min(panelX, editor.getWidth() - width - edgeInset));
        boolean clamped = (int) panelX != rawPanelX;
        // THE SPACE BELOW CAN BE NEGATIVE AND IS NOT A HEIGHT. With the caret on the last fully visible row, panelY
        // lands half a row past the editor's bottom, so restY is -rowHeight/2; that number went into setMaxHeight and
        // then into setSize, and a window with a negative height is on screen and invisible while isShowing() is true.
        setMaxHeight(Math.max(0, (int) restY));
        // The clamp above is the whole point of this branch, so the app states the geometry it produced: the
        // ACCEPT-SIDE-RIGHT row reads the last popup-pos line out of logcat and asserts that the unclamped
        // right edge would have crossed the editor and that the clamped one sits exactly one inset inside it.
        // Written on a placement change only: a line per frame floods logcat and buries the crash check.
        // THE POPUP'S OWN VERTICAL PLACEMENT, IN SCREEN PX, so a row can say "above the caret, not clipped by the IME or
        // the tab strip" by comparing numbers instead of measuring a screenshot. THE LINE IS PUBLISHED AFTER THE
        // PLACEMENT LANDS, NOT WHEN IT IS DECIDED: run 50579930462's ACCEPT-IME-FLUSH read y=0 h=525 for a two-item list
        // against caretTop 1381, and y=866 h=515 for the eighty-two-item list in the same row on the same build. Both
        // placements were flush in their frames - the short one's numbers were the ones the content view still reported
        // when the line was written: the popup window had been moved but its content had not been laid out at the new
        // position yet, so it reported the window origin and the previous list's height. A row that reads the last
        // popup-pos line read a position the app had already left, and a genuine defect would have looked the same.
        // publishPlacement asks again next frame until the content view's own position agrees with the placement this
        // call made, and says view-unsettled when it still does not, so the two are never confused.
        final int placeX = (int) panelX + editor.getOffsetX();
        final int placeY = (int) panelY + editor.getOffsetY();
        final int placeW = width, placeH = height;
        final int[] edScreen = new int[2];
        editor.getLocationOnScreen(edScreen);
        final String posHead = "popup-pos rawRight=" + (rawPanelX + width) + " editorW=" + editor.getWidth()
                + " clamped=" + clamped + " x=" + (int) panelX + " w=" + width
                + " right=" + ((int) panelX + width) + " margin=" + (editor.getWidth() - ((int) panelX + width))
                + " inset=" + (int) edgeInset + " flipped=" + flippedAbove;
        final String posTail = " items=" + (adapter == null ? 0 : adapter.getCount())
                + (geometry == null ? "" : " " + geometry.extra());
        setLocation(placeX, placeY);
        setSize(placeW, placeH);
        // THE ANCHOR IS THE EDITOR'S OWN TOP PLUS panelY, AND offsetY IS NOT ADDED. panelY is already a view coordinate -
        // aboveY subtracts editor.getOffsetY() before the flip arithmetic touches it - so adding the scroll again counts
        // it twice. Run 50583973977 is that number: the two-item list was placed at 294 + 851 = 1145, which is exactly
        // where its content view reported itself, and the line said 2074 because 929 of editor scroll had been added on
        // top. setLocation below keeps panelY + offsetY, which is a window coordinate and is not the same quantity.
        final int gen = ++placementGen;
        // A PLACEMENT MADE FOR A VISIBLE POPUP PUBLISHES NOTHING IF THE POPUP HAS BEEN DISMISSED BY THE TIME THE LINE IS
        // WRITTEN (ACCEPT-ROTATE-POPUP, run 50595680905). The publish waits up to three frames for the content view to
        // be laid out at the new position, and a rotation hides the popup inside that window: the log has
        // `popup-hide n=12 reason=layout-change` at 07:24:18.029 and a `popup-pos ... posSrc=anchor-unsettled` at
        // 07:24:18.109, with no show and no trigger between them. A hidden popup must not publish a position, and before
        // the wait existed it could not, because the line was written inside the placement.
        final boolean wasShowing = isShowing();
        publishPlacement(posHead, posTail, placementScreenY(edScreen[1], (int) panelY), editor.getRowHeight(), gen, wasShowing, 0);
    }

    /** How many frames publishPlacement may wait for the popup's content to be laid out at the placement it just made. */
    private static final int PLACEMENT_SETTLE_ATTEMPTS = 3;

    /**
     * Which placement the line is about. A flipped popup is placed twice per update - once before the real height is set
     * and once after - and the first call's frame-delayed retries outlive the second call, so without this the older
     * placement publishes last and the row reads a position the newer placement had already corrected. A publish whose
     * generation is not the current one is dropped.
     */
    private int placementGen = 0;

    /**
     * Has the popup's content view been laid out at the placement this call just made?
     *
     * <p>The content view lives inside a popup window that is created at the window origin and moved afterwards, so
     * until that move is laid out it reports the origin and the previous list's height. The placement this call made
     * puts the window at {@code anchorY}, so a child whose own position is more than a row away from it has not been
     * laid out for this placement yet. Pure, and public only so the app module's JVM test can hold it: it is the whole
     * defect in one line and needs no device.
     */
    public static boolean posSettled(int childY, int childH, int anchorY, int tolerancePx) {
        if (childH <= 0) return false;
        return Math.abs(childY - anchorY) <= Math.max(1, tolerancePx);
    }

    /**
     * May this line be written at all? A placement made for a popup that was on screen publishes nothing once that popup
     * has been dismissed - the position of a popup that is not there is not a fact about the app, and ACCEPT-ROTATE-POPUP
     * requires zero of them after the layout change that hid it. A placement made before the first show still publishes,
     * because the popup is about to be on screen and that is the position it will be shown at.
     */
    public static boolean shouldPublish(boolean wasShowing, boolean showing) {
        return !(wasShowing && !showing);
    }

    /**
     * Does this publish belong to the request that is still the live one? The callback that publishes a list is posted to
     * the editor's handler, so it can run after a newer request has replaced the one it was created for; and hide()
     * cancels the running request by nulling {@code completionThread}, so a publish can arrive with no request behind it
     * at all. Neither may touch the window: the list such a publish carries is not the list on screen, and when it is
     * empty it takes the empty-list branch, which hides and therefore cancels the request that is still producing items.
     * Run 51477668323: eleven items for prefix 'A' at 25.446, an empty publish from an earlier request at 25.460, and
     * that request's CompletionCancelledException at CompletionPublisher:278 at 25.461.
     *
     * @param publishRequestTime the request this publish was started for
     * @param liveRequestTime    the request the window is on now
     * @param threadAlive        whether a completion thread is still behind the live request
     */
    public static boolean publishIsCurrent(long publishRequestTime, long liveRequestTime, boolean threadAlive) {
        return publishRequestTime == liveRequestTime && threadAlive;
    }

    /**
     * Where the placement puts the popup on screen: the editor's own screen y plus panelY, which is already a view
     * coordinate. The scroll offset is not part of it - {@code aboveY} has subtracted it before the flip arithmetic
     * runs, so adding {@code editor.getOffsetY()} here counts it twice and reports a position under the keyboard (run
     * 50583973977: 294 + 851 = 1145, reported as 2074 with 929 of scroll added).
     */
    public static int placementScreenY(int editorScreenY, int panelY) {
        return editorScreenY + panelY;
    }

    /**
     * The y the line reports: the content view's own position when it agrees with the placement, the placement when it
     * does not. A child that never settles is not a position the app is at, so reporting it is how run 50582614654 read
     * a flush popup as y=0.
     */
    public static int reportedY(int childY, int childH, int anchorY, int tolerancePx) {
        return posSettled(childY, childH, anchorY, tolerancePx) ? childY : anchorY;
    }

    /**
     * The height the line reports: the content view's own when it agrees, the window's own otherwise - a child that has
     * not been laid out for the new list is still carrying the previous list's height (525 for a two-item popup in run
     * 50579930462).
     */
    public static int reportedH(int childY, int childH, int anchorY, int windowH, int tolerancePx) {
        return posSettled(childY, childH, anchorY, tolerancePx) ? childH : windowH;
    }

    /**
     * Writes the popup-pos line, asking again next frame while the content view's own position disagrees with the
     * placement. Never hides a disagreement: after {@link #PLACEMENT_SETTLE_ATTEMPTS} frames the line is published from
     * the placement with {@code posSrc=anchor-unsettled}, and the child's own stale numbers go on it as
     * {@code childY}/{@code childH}. A placement that is genuinely wrong therefore still reads wrong in {@code y} and
     * {@code h}; what it never does is read a position the app is not at.
     */
    private void publishPlacement(final String head, final String tail, final int anchorY, final int tolerancePx, final int gen, final boolean wasShowing, final int attempt) {
        if (gen != placementGen) return;   // a newer placement has already decided what the line says
        if (!shouldPublish(wasShowing, isShowing())) return;   // it was dismissed while this line waited to be written
        final View content = layout == null ? null : layout.getCompletionList();
        int y = -1, h = -1;
        if (content != null && content.getHeight() > 0) {
            final int[] loc = new int[2];
            content.getLocationOnScreen(loc);
            y = loc[1];
            h = content.getHeight();
        }
        final int childY = y, childH = h;
        final boolean settled = posSettled(childY, childH, anchorY, tolerancePx);
        if (!settled && attempt < PLACEMENT_SETTLE_ATTEMPTS && isShowing()) {
            editor.postDelayed(new Runnable() {
                @Override
                public void run() {
                    publishPlacement(head, tail, anchorY, tolerancePx, gen, wasShowing, attempt + 1);
                }
            }, 16);
            return;
        }
        // THE PLACEMENT IS WHAT IS REPORTED WHEN THE CONTENT VIEW WILL NOT SETTLE. Publishing the child's numbers there
        // was the second half of this defect: run 50582614654 read y=0 h=515 for a short list that had been placed
        // flush, because the child was still reporting the window origin and the previous list's height and the line
        // said so with posSrc=view-unsettled. The child's own numbers stay on the line as childY/childH, so a placement
        // that is really wrong still reads wrong - it reads wrong in y and h, which is where a reader looks.
        final String src = settled ? "view" : (childY < 0 ? "anchor" : "anchor-unsettled");
        final int outY = reportedY(childY, childH, anchorY, tolerancePx);
        final int outH = reportedH(childY, childH, anchorY, getHeight(), tolerancePx);
        final String msg = head + " y=" + outY + " h=" + outH + " posSrc=" + src
                + (settled ? "" : " childY=" + childY + " childH=" + childH) + tail;
        if (!msg.equals(lastPosLog)) {
            lastPosLog = msg;
            android.util.Log.i("KeyPort", msg);
        }
    }

    /**
     * @see #setCompletionWndPositionMode(int)
     */
    public int getCompletionWndPositionMode() {
        return completionWndPosMode;
    }

    /**
     * Set how should we control the position&size of completion window
     *
     * @see #WINDOW_POS_MODE_AUTO
     * @see #WINDOW_POS_MODE_FOLLOW_CURSOR_ALWAYS
     * @see #WINDOW_POS_MODE_FULL_WIDTH_ALWAYS
     */
    public void setCompletionWndPositionMode(int mode) {
        completionWndPosMode = mode;
        updateCompletionWindowPosition();
    }

    /**
     * Replace the layout of completion window
     */
    @SuppressWarnings("unchecked")
    public void setLayout(@NonNull CompletionLayout layout) {
        this.layout = layout;
        layout.setEditorCompletion(this);
        setContentView(layout.inflate(editor.getContext()));
        applyColorScheme();
        if (adapter != null) {
            this.layout.getCompletionList().setAdapter(adapter);
        }
    }

    @Override
    public boolean isEnabled() {
        return enabled;
    }

    @Override
    public void setEnabled(boolean enabled) {
        this.enabled = enabled;
        eventManager.setEnabled(enabled);
        // do cleanup if disabled
        if (!enabled) {
            cancelCompletion();
            hide("disabled");
        }
    }

    /**
     * Check if the completion background worker is running
     */
    public boolean isCompletionInProgress() {
        final var thread = completionThread;
        return super.isShowing() || requestShow > requestHide || (thread != null && thread.isAlive());
    }

    /**
     * Some layout may support to display more animations,
     * this method provides control over the animation of the layout。
     *
     * @see CompletionLayout#setEnabledAnimation(boolean)
     */
    public void setEnabledAnimation(boolean enabledAnimation) {
        layout.setEnabledAnimation(enabledAnimation);
    }

    /**
     * Set adapter for auto-completion window
     * This will take effect next time the window updates
     *
     * @param adapter New adapter, maybe null
     */
    @SuppressWarnings("unchecked")
    public void setAdapter(@Nullable EditorCompletionAdapter adapter) {
        this.adapter = adapter;
        if (adapter == null) {
            this.adapter = new DefaultCompletionItemAdapter();
        }

        layout.getCompletionList().setAdapter(adapter);
    }

    @Override
    public void show() {
        if (cancelShowUp || !isEnabled()) {
            // THE LAST SILENT STOP BETWEEN A PUBLISHED LIST AND THE SCREEN. The publish route now writes its line and the
            // throttle writes its deferral, but show() could return here with nothing at all - and this is the call that
            // turns published items into a visible popup. A request that arrived while the IME was composing left a window
            // with a publish line, no placement and no way to tell why. The two flags are the whole decision.
            android.util.Log.i("KeyPort", "popup-show-skipped cancelShowUp=" + cancelShowUp + " enabled=" + isEnabled());
            return;
        }
        requestShow = System.currentTimeMillis();
        final var requireRequest = requestTime;
        editor.postDelayedInLifecycle(() -> {
            if (requestHide < requestShow && requestTime == requireRequest) {
                super.show();
            }
        }, 70);
    }

    /**
     * Hide the completion window
     */
    public void hide() {
        hide("unspecified");
    }

    /**
     * Hide the completion window, naming why. Every caller already knows the reason - a layout change, Esc, an Enter or
     * Tab that does not match the typed prefix, a content or selection change, the no-anchor guard - so it is passed in
     * here rather than inferred afterwards from a screenshot.
     *
     * THE REASON IS LOGGED AND NEVER BRANCHED ON. What the popup does is unchanged by it; this is the one funnel every
     * dismissal already went through, and the line is what lets a row say why the list went away. The prefix is
     * "popup-hide", distinct from the grammar lines ("tm: ...") that the f13 rows grep for exact prefixes.
     *
     * A dismissal while something was showing always logs, with a counter, because two identical dismissals are two
     * facts. A hide while nothing was showing logs once per reason: several guards call it on every keystroke.
     */
    public void hide(String reason) {
        boolean wasShowing = isShowing();
        super.dismiss();
        cancelCompletion();
        requestHide = System.currentTimeMillis();
        // EVERY CALL LOGS, AND THE COUNT IS WHAT SAYS HOW MANY. A dismissal while something was showing always logged,
        // but a hide while nothing was showing logged once per reason (lastHideWhenHidden), so "no reason=require-throttle
        // line in this window" meant either "the branch did not run" or "it ran and was logged once earlier" - two
        // different facts with one reading. That is the class this tree keeps closing: an absent line is not evidence.
        // The dedupe existed because several guards call hide() on every keystroke; the cost it avoided does not exist for
        // a row that windows by line count, and it rewarded reading the whole cumulative log instead.
        // The counter replaces the guard: the nth hide of a reason is visible without counting lines, and the prefix
        // "popup-hide" is unchanged so every existing reader still matches. popup-hide-notshowing keeps its own name
        // because it means something different - nothing was on screen to dismiss.
        if (wasShowing) {
            hideCount++;
            android.util.Log.i("KeyPort", "popup-hide n=" + hideCount + " reason=" + reason + " selection=" + currentSelection);
        } else {
            int n = hideCountHidden.merge(reason, 1, Integer::sum);
            android.util.Log.i("KeyPort", "popup-hide-notshowing n=" + n + " reason=" + reason);
        }
    }

    public Context getContext() {
        return editor.getContext();
    }

    public int getCurrentPosition() {
        return currentSelection;
    }

    /**
     * Apply colors for self
     */
    public void applyColorScheme() {
        EditorColorScheme colors = editor.getColorScheme();
        layout.onApplyColorScheme(colors);
    }

    /**
     * Change layout to loading/idle
     *
     * @param state Whether loading
     */
    public void setLoading(boolean state) {
        loading = state;
        if (state) {
            editor.postDelayedInLifecycle(() -> {
                if (loading) {
                    layout.setLoading(true);
                }
            }, SHOW_PROGRESS_BAR_DELAY);
        } else {
            layout.setLoading(false);
        }
    }

    /**
     * Highlight matched label
     * <p>
     * Only relevant when the list has been filtered using {@link Comparators#filterCompletionItems(ContentReference, CharPosition, Collection)}.
     * <p>
     * This sorting is used by default, so manual configuration is usually unnecessary.
     *
     * @param state Whether highlight
     */
    public void setHighlightMatchedLabel(boolean state) {
        highlightMatchedLabel = state;
    }

    /**
     * Move selection down
     */
    public void moveDown() {
        var adpView = layout.getCompletionList();
        if (currentSelection + 1 >= adpView.getAdapter().getCount()) {
            return;
        }
        currentSelection++;
        ((EditorCompletionAdapter) adpView.getAdapter()).notifyDataSetChanged();
        ensurePosition();
    }

    /**
     * Move selection up
     */
    public void moveUp() {
        var adpView = layout.getCompletionList();
        if (currentSelection - 1 < 0) {
            return;
        }
        currentSelection--;
        ((EditorCompletionAdapter) adpView.getAdapter()).notifyDataSetChanged();
        ensurePosition();
    }

    /**
     * Make current selection visible
     */
    private void ensurePosition() {
        if (currentSelection != -1)
            layout.ensureListPositionVisible(currentSelection, adapter.getItemHeight());
    }

    /**
     * Select current position
     *
     * @return if the action is performed
     */
    public boolean select() {
        return select(currentSelection);
    }

    /**
     * Select the given position
     *
     * @param pos Index of auto complete item
     * @return if the action is performed
     */
    public boolean select(int pos) {
        if (pos == -1) {
            return false;
        }
        var adpView = layout.getCompletionList();
        var item = ((EditorCompletionAdapter) adpView.getAdapter()).getItem(pos);
        Cursor cursor = editor.getCursor();
        final var completionThread = this.completionThread;
        if (!cursor.isSelected() && completionThread != null) {
            cancelShowUp = true;
            editor.beginComposingTextRejection();
            editor.getText().beginBatchEdit();
            editor.restartInput();
            try {
                item.performCompletion(editor, editor.getText(), completionThread.requestPosition);
                editor.updateCursor();
            } finally {
                editor.getText().endBatchEdit();
                editor.endComposingTextRejection();
                cancelShowUp = false;
            }
            editor.restartInput();
        }
        hide("commit");
        return true;
    }

    /**
     * Stop previous completion thread
     */
    public void cancelCompletion() {
        if (pendingCompletion != null) {
            // A DEFERRAL THAT IS TAKEN BACK MUST SAY SO. This is the only place a throttled keystroke's deferred request
            // can be cancelled, and it used to remove the callback and write nothing: "the deferred request never ran"
            // and "it ran and returned at requireCompletion's first guard" were then the same reading from a log, which
            // is how ACCEPT-PY-THROTTLE came to call a missing popup a dropped keystroke. The reason is on the adjacent
            // popup-hide/popup-hide-notshowing line that the caller wrote just before this, so this line names only the
            // fact and the two are read together.
            android.util.Log.i("KeyPort", "popup-deferred-dropped");
            editor.getHandler().removeCallbacks(pendingCompletion);
            pendingCompletion = null;
        }
        var previous = completionThread;
        if (previous != null && previous.isAlive()) {
            previous.cancel();
            previous.requestTimestamp = -1;
        }
        completionThread = null;
    }

    /**
     * Check cursor position's span.
     * If {@link io.github.rosemoe.sora.lang.styling.TextStyle#NO_COMPLETION_BIT} is set, true is returned.
     */
    public boolean checkNoCompletion() {
        var pos = editor.getCursor().left();
        var styles = editor.getStyles();
        return StylesUtils.checkNoCompletion(styles, pos);
    }

    /**
     * Start completion at current selection position
     */
    public void requireCompletion() {
        if (cancelShowUp || !isEnabled()) {
            return;
        }
        var text = editor.getText();
        if (text.getCursor().isSelected() || checkNoCompletion()) {
            hide("require-nocompletion");
            return;
        }
        if (System.nanoTime() - requestTime < editor.getProps().cancelCompletionNs) {
            // A THROTTLED KEYSTROKE IS DEFERRED, NOT DROPPED. This branch used to hide the list, move `requestTime` to now
            // and start nothing, so the last key of a burst - the one the user is waiting on - produced no request at all,
            // and the window only came up when some later key did. Measured on the device: typing A. at normal speed left
            // no popup until another key was pressed, while A, a two-second pause and then the dot produced it on its own.
            // hide() still supersedes the request that was running for the earlier prefix, so exactly one request runs,
            // and it runs when the keys stop rather than on the first key of the burst.
            // KEYPORT LOCAL MODIFICATION - KEEP THIS WHEN BUMPING sora-editor. A throttled keystroke used to dismiss the
            // window and then defer the request, so a burst of typing tore the popup down on every character and rebuilt it
            // when the keys stopped: from outside, a list that vanishes as you type. The deferral and the supersede are
            // right and are kept - cancelCompletion() still drops the older request and the deferred run still logs
            // popup-deferred-ran - but a window that is already showing is now left on screen for the deferred publish to
            // replace. A window that is NOT showing is dismissed exactly as before, because there is nothing to keep and
            // the hide is what names the throttle in the log.
            if (isShowing()) {
                cancelCompletion();
            } else {
                hide("require-throttle");
            }
            final long waitMs = Math.max(1L,
                    (editor.getProps().cancelCompletionNs - (System.nanoTime() - requestTime)) / 1_000_000L);
            if (pendingCompletion != null) {
                editor.getHandler().removeCallbacks(pendingCompletion);
            }
            final long deferredWaitMs = waitMs;
            pendingCompletion = () -> {
                pendingCompletion = null;
                // THE DEFERRED REQUEST FIRING IS THE FACT THE ROW NEEDS. Everything after this point can return without a
                // line - requireCompletion's first guard is silent for cancelShowUp and !isEnabled - so a window with no
                // publish line and no popup-pos line cannot otherwise tell a request that ran and returned from one that
                // never ran at all. Written before the call, not after, because the call is what may return early.
                android.util.Log.i("KeyPort", "popup-deferred-ran waitMs=" + deferredWaitMs);
                requireCompletion();
            };
            editor.getHandler().postDelayed(pendingCompletion, waitMs);
            return;
        }
        cancelCompletion();
        requestTime = System.nanoTime();
        currentSelection = -1;
        // A PUBLISH BELONGS TO THE REQUEST THAT STARTED IT, and the condition is named rather than buried here so it can be
        // tested and cited: see publishIsCurrent for the run that shows what an unguarded callback does to the live request.
        final long thisRequestTime = requestTime;
        publisher = new CompletionPublisher(editor.getHandler(), () -> {
            if (!publishIsCurrent(thisRequestTime, requestTime, completionThread != null)) {
                // A DROPPED PUBLISH IS NOT AN ABSENT ONE. This callback is the only route from published items to a drawn
                // list, and it used to return here with nothing written: run 52415117359's throttle window carries
                // `py-complete published jedi=3 snippets=0 prefix='pr'` and no popup-pos line at all, which reads as
                // "published and never drawn" and could not say why. The three arguments are printed because they are
                // what decides it: a newer request (times differ) is the deferral working, and a dead thread with equal
                // times is a publish that arrived after its own request was cancelled.
                android.util.Log.i("KeyPort", "popup-publish-dropped this=" + thisRequestTime + " live=" + requestTime
                        + " threadAlive=" + (completionThread != null));
                return;
            }
            var items = publisher.getItems();
            if (highlightMatchedLabel) {
                Comparators.highlightMatchLabel(items, editor.getColorScheme());
            }
            if (lastAttachedItems == null || lastAttachedItems.get() != items) {
                adapter.attachValues(this, items);
                adapter.notifyDataSetInvalidated();
                lastAttachedItems = new WeakReference<>(items);
            } else {
                adapter.notifyDataSetChanged();
            }
            if (editor.getProps().moveSelectionToFirstForKeyboard &&
                    KeyboardUtils.INSTANCE.isHardKeyboardConnected(getContext()) &&
                    currentSelection == -1) {
                moveDown();
            }
            float newHeight = adapter.getItemHeight() * adapter.getCount();
            if (newHeight == 0) {
                // AN EMPTY LIST ENDS HERE, IT DOES NOT GO ON TO SIZE AND SHOW ITSELF. hide() dismisses synchronously, so
                // the `if (!isShowing()) show()` at the end of this callback saw a dismissed window and put it straight
                // back up - at the height computed above, which is zero. The result was a shown, zero-height popup
                // holding no items: `popup-show left=65 top=283 w=274 h=0 showing=true`, then 555ms later
                // `commit-key k=61 showing=true inProgress=true sel=-1 thread=false count=0 hide=empty-list`, and Tab
                // fell through to the editor as four spaces of indent. A list with no rows has nothing to place, size or
                // show, and a window that is visible while it holds nothing is what made the key decision look wrong.
                hide("empty-list");
                return;
            }
            updateCompletionWindowPosition();
            // A LIST NEVER ASKS FOR A NEGATIVE HEIGHT: maxHeight is space, and space cannot be less than none.
            setSize(getWidth(), Math.max(0, (int) Math.min(newHeight, maxHeight)));
            if (flippedAbove) {
                // The flip anchors the window by its height, but the final height only lands in setSize
                // above: re-anchor so the bottom edge stays flush with the caret row top. Not done for the
                // below-caret path so an in-flight make-room scroll is not disturbed.
                updateCompletionWindowPosition(false);
            }
            resetScrollPosition();
            if (!isShowing()) {
                show();
            }
        }, editor.getEditorLanguage().getInterruptionLevel());
        completionThread = new CompletionThread(requestTime, publisher);
        setLoading(true);
        completionThread.start();
    }

    public void setMaxHeight(int height) {
        maxHeight = height;
    }

    public void resetScrollPosition() {
        editor.postDelayedInLifecycle(() -> {
            layout.ensureListPositionVisible(0, 0);
        },10);
    }

    /**
     * Auto-completion Analyzing thread
     *
     * @author Rosemoe
     */
    public class CompletionThread extends Thread implements TextReference.Validator {

        private final Bundle extraData;
        private final CharPosition requestPosition;
        private final Language targetLanguage;
        private final ContentReference contentRef;
        private final CompletionPublisher localPublisher;
        private long requestTimestamp;
        private boolean aborted;

        public CompletionThread(long requestTime, @NonNull CompletionPublisher publisher) {
            requestTimestamp = requestTime;
            requestPosition = editor.getCursor().left();
            targetLanguage = editor.getEditorLanguage();
            contentRef = new ContentReference(editor.getText());
            contentRef.setValidator(this);
            localPublisher = publisher;
            extraData = editor.getExtraArguments();
            aborted = false;
        }

        /**
         * Abort the completion thread
         */
        public void cancel() {
            aborted = true;
            var level = targetLanguage.getInterruptionLevel();
            if (level == Language.INTERRUPTION_LEVEL_STRONG) {
                interrupt();
            }
            localPublisher.cancel();
        }

        public boolean isCancelled() {
            return aborted;
        }

        @Override
        public void validate() {
            if (requestTime != requestTimestamp || aborted) {
                throw new CompletionCancelledException();
            }
        }

        @Override
        public void run() {
            try {
                targetLanguage.requireAutoComplete(contentRef, requestPosition, localPublisher, extraData);
                if (localPublisher.hasData()) {
                    if (completionThread == Thread.currentThread()) {
                        localPublisher.updateList(true);
                    } else {
                        // THE ITEMS WERE PUBLISHED AND THIS THREAD NO LONGER OWNS THE WINDOW. updateList is what posts the
                        // callback that draws them, so skipping it leaves published items with no route to the screen and
                        // no line anywhere - the exact shape of a window that carries a publish line and no placement.
                        android.util.Log.i("KeyPort", "popup-publish-unrouted");
                    }
                } else {
                    // KEYPORT LOCAL MODIFICATION - KEEP THIS WHEN BUMPING sora-editor. This was a method reference to the
                    // no-argument hide(), which is hide("unspecified"): a request that finished having published NOTHING -
                    // the commonest empty case there is - dismissed the window without saying why. Measured on the device:
                    // "jedi=0 snippets=0 prefix='' member=true" followed 54 ms later by "popup-hide n=2
                    // reason=unspecified". A grep for hide() cannot see ::hide, which is why the sweep that named the
                    // editor's two callers missed this one. The reason is the vocabulary this file already uses for a
                    // publish that produced nothing: empty-list, the same word as the branch at :979.
                    editor.postInLifecycle(() -> hide("empty-list"));
                }
                editor.postInLifecycle(() -> setLoading(false));
            } catch (Exception e) {
                if (e instanceof CompletionCancelledException) {
                    Log.v("CompletionThread", "Completion is cancelled");
                } else {
                    Log.e("CompletionThread", "Completion failed", e);
                }
            }
        }


    }

}

