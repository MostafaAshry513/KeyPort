#!/usr/bin/env python3
import unittest
from r12_kotlin_assert import diagnostic, arm


def results(pre='PASS', definition='FAIL', diag='FAIL', extra=''):
    return ('| R12-KT-PRE | fixture | ' + pre + ' | ok |\n'
            '| R12-KT-DEF | F12 | ' + definition + ' | No definition returned: ' + extra + ' |\n'
            '| R12-KT-DIAG | errors | ' + diag + ' | No Kotlin diagnostic returned: missing |\n')


class KotlinControlTest(unittest.TestCase):
    def test_planted_error(self):
        self.assertTrue(diagnostic('<hierarchy><node text="E 2:22  Type mismatch: inferred type is String but Int was expected"/></hierarchy>'))

    def test_other_line_rejected(self):
        self.assertFalse(diagnostic('<hierarchy><node text="E 1:12  Type mismatch"/></hierarchy>'))

    def test_stdlib_error_rejected(self):
        self.assertFalse(diagnostic('<hierarchy><node text="E 2:22  Cannot access built-in declaration"/></hierarchy>'))

    def test_source_text_rejected(self):
        self.assertFalse(diagnostic('<hierarchy><node text="val broken: Int = Type mismatch"/></hierarchy>'))

    def test_before_and_after(self):
        for mode in ('absent-before', 'absent-after'):
            self.assertIn('EXPECTED RED', arm(mode, results(), 1, 1))

    def test_stale_green_rejected(self):
        with self.assertRaises(AssertionError):
            arm('absent-after', results(definition='PASS', diag='PASS'), 1, 1)

    def test_wrong_layer_rejected(self):
        with self.assertRaises(AssertionError):
            arm('absent-before', results(pre='FAIL'), 0, 0)

    def test_crash_rejected(self):
        with self.assertRaises(AssertionError):
            arm('absent-after', results(extra='crash in logcat'), 1, 1)

    def test_accidental_launch_rejected(self):
        with self.assertRaises(AssertionError):
            arm('absent-before', results(), 0, 1)

    def test_repeated_id_rejected(self):
        # Two rows under one id do not say which row the arm should judge. The reader this replaced kept the last
        # one, so a stale PASS appended to an old table turned a FAIL into a green.
        with self.assertRaises(AssertionError):
            arm('absent-after', results() + '| R12-KT-DEF | F12 | PASS | No definition returned: stale |\n', 1, 1)

    def test_pipe_in_feature_cell_still_reads_the_verdict(self):
        # The verdict is found by value, not by column position: a pipe in the feature cell must not move it.
        piped = ('| R12-KT-PRE | fixture | PASS | ok |\n'
                 '| R12-KT-DEF | F12 | definition | FAIL | No definition returned: missing |\n'
                 '| R12-KT-DIAG | errors | FAIL | No Kotlin diagnostic returned: missing |\n')
        self.assertIn('EXPECTED RED', arm('absent-after', piped, 1, 1))

    def test_live(self):
        self.assertIn('GREEN', arm('live', results(definition='PASS', diag='PASS'), 0, 1))

    def test_live_no_launch_rejected(self):
        with self.assertRaises(AssertionError):
            arm('live', results(definition='PASS', diag='PASS'), 0, 0)

    def test_live_no_launch_blames_the_launch_not_the_verdicts(self):
        # Run 48363730508 wrote both rows as FAIL for a leg whose launch counter is the only thing that says whether a
        # server existed. With no launch the rows are NO-SIGNAL, so the control must say that and not "both feature
        # assertions" - which reads as a product red for a leg that never reached the product.
        rows = ('| R12-KT-PRE | fixture | PASS | ok |\n'
                '| R12-KT-DEF | F12 | MANUAL | NO-SIGNAL: the app never started a Kotlin server during this leg |\n'
                '| R12-KT-DIAG | errors | MANUAL | NO-SIGNAL: the app never started a Kotlin server during this leg |\n')
        with self.assertRaises(AssertionError) as caught:
            arm('live', rows, 0, 0)
        self.assertIn('never launched', str(caught.exception))
        self.assertIn('NO-SIGNAL', str(caught.exception))
        self.assertNotIn('both feature assertions', str(caught.exception))

    def test_live_launched_with_no_answer_is_a_product_red(self):
        with self.assertRaises(AssertionError) as caught:
            arm('live', results(definition='FAIL', diag='FAIL'), 0, 1)
        self.assertIn('both feature assertions', str(caught.exception))
        self.assertIn('launches 0->1', str(caught.exception))


if __name__ == '__main__':
    unittest.main()
