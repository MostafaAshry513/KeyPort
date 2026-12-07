#!/usr/bin/env python3
"""Self-test: each R03 verdict gets the screen an honest run produces and the screen a broken build produces.

The broken case is named for the build it stands for, because a verdict that cannot fail is worse than no row.
"""
import unittest

from r03_tab_assert import tab_renamed, tab_kept_after_delete, expanded_survives_refresh, deleted_says


class RenameTest(unittest.TestCase):
    def test_tab_updated_passes(self):
        before = ["kptree", "da", "fa.txt", "fa.txt", "Ln 1, Col 1"]
        after = ["kptree", "da", "fb.txt", "fb.txt", "Renamed to fb.txt", "Ln 1, Col 1"]
        ok, why = tab_renamed(before, after, "fa.txt", "fb.txt", "kptree")
        self.assertTrue(ok, why)

    def test_tab_updated_with_the_sidebar_closed_passes(self):
        # Phone width: the tree floats over the editor and is closed, so only the tab carries the name.
        before = ["fa.txt", "Ln 1, Col 1"]
        after = ["fb.txt", "Renamed to fb.txt", "Ln 1, Col 1"]
        ok, why = tab_renamed(before, after, "fa.txt", "fb.txt", "kptree")
        self.assertTrue(ok, why)

    def test_stale_tab_fails(self):
        # The build this row exists for: renamed on disk, tab left showing the old name.
        before = ["da", "fa.txt", "fa.txt"]
        after = ["da", "fb.txt", "fa.txt", "Renamed to fb.txt"]
        ok, why = tab_renamed(before, after, "fa.txt", "fb.txt", "kptree")
        self.assertFalse(ok, why)

    def test_tab_closed_by_the_rename_fails(self):
        # A rename that drops the open tab: no stale name, but the user lost the buffer. Only the tree row is
        # left, and the tree is on screen (the root label is in the dump), so the count is one short.
        before = ["kptree", "da", "fa.txt", "fa.txt"]
        after = ["kptree", "da", "fb.txt", "Renamed to fb.txt"]
        ok, why = tab_renamed(before, after, "fa.txt", "fb.txt", "kptree")
        self.assertFalse(ok, why)

    def test_dirty_tab_bullet_still_counts(self):
        # An unsaved tab renders "● name"; it is still that file's tab.
        before = ["kptree", "da", "fa.txt", "\u25cf fa.txt"]
        after = ["kptree", "da", "fb.txt", "\u25cf fb.txt"]
        ok, why = tab_renamed(before, after, "fa.txt", "fb.txt", "kptree")
        self.assertTrue(ok, why)

    def test_no_open_tab_before_fails(self):
        # Precondition missing: no tab was ever opened, so nothing could have gone stale.
        before = ["kptree", "da"]
        after = ["da", "fb.txt", "fb.txt"]
        ok, why = tab_renamed(before, after, "fa.txt", "fb.txt", "kptree")
        self.assertFalse(ok, why)


class DeleteOpenTest(unittest.TestCase):
    def test_tab_and_caret_pass(self):
        after = ["da", "fb.txt", "fd.txt", "Ln 1, Col 1"]
        ok, why = tab_kept_after_delete(after, "fd.txt")
        self.assertTrue(ok, why)

    def test_tab_closed_silently_fails(self):
        # The build this row exists for: the file is gone and the tab with it, taking unsaved text along.
        after = ["da", "fb.txt", "Ln 1, Col 1"]
        ok, why = tab_kept_after_delete(after, "fd.txt")
        self.assertFalse(ok, why)

    def test_editor_gone_fails(self):
        after = ["da", "fb.txt", "fd.txt"]
        ok, why = tab_kept_after_delete(after, "fd.txt")
        self.assertFalse(ok, why)


class ExpandTest(unittest.TestCase):
    def test_expanded_folder_survives_refresh_passes(self):
        before = ["da", "sub.txt", "fb.txt"]
        after = ["da", "sub.txt", "fb.txt", "fd2.txt"]
        ok, why = expanded_survives_refresh(before, after, "sub.txt", "fd2.txt")
        self.assertTrue(ok, why)

    def test_refresh_collapsed_the_folder_fails(self):
        before = ["da", "sub.txt", "fb.txt"]
        after = ["da", "fb.txt", "fd2.txt"]
        ok, why = expanded_survives_refresh(before, after, "sub.txt", "fd2.txt")
        self.assertFalse(ok, why)

    def test_refresh_never_happened_fails(self):
        before = ["da", "sub.txt", "fb.txt"]
        after = ["da", "sub.txt", "fb.txt"]
        ok, why = expanded_survives_refresh(before, after, "sub.txt", "fd2.txt")
        self.assertFalse(ok, why)

    def test_folder_was_never_expanded_fails(self):
        before = ["da", "fb.txt"]
        after = ["da", "fb.txt", "fd2.txt"]
        ok, why = expanded_survives_refresh(before, after, "sub.txt", "fd2.txt")
        self.assertFalse(ok, why)


if __name__ == "__main__":
    unittest.main()


class DeleteSaysTest(unittest.TestCase):
    def test_the_sentence_passes(self):
        after = ["fb.txt", "fd.txt",
                 "Plain text   Ln 1, Col 1   UTF-8   LF   darcula   Deleted. 1 open tab(s) keep their unsaved "
                 "text; save as to keep them."]
        ok, why = deleted_says(after)
        self.assertTrue(ok, why)

    def test_a_bare_deleted_fails(self):
        # The build this row exists for: it deletes the file and says nothing about the buffer that is still open.
        after = ["fb.txt", "fd.txt", "Plain text   Ln 1, Col 1   UTF-8   LF   darcula   Deleted."]
        ok, why = deleted_says(after)
        self.assertFalse(ok, why)

    def test_no_message_at_all_fails(self):
        # The delete never happened, or the status line never changed.
        after = ["fb.txt", "fd.txt", "Plain text   Ln 1, Col 1   UTF-8   LF   darcula"]
        ok, why = deleted_says(after)
        self.assertFalse(ok, why)

    def test_empty_screen_fails(self):
        ok, why = deleted_says([])
        self.assertFalse(ok, why)
