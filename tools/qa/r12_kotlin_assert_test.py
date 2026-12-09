#!/usr/bin/env python3
import unittest
from r12_kotlin_assert import diagnostic, arm


def results(pre='PASS', definition='FAIL', diag='FAIL', extra='', ctl=None):
    rows = ('| R12-KT-PRE | fixture | ' + pre + ' | ok |\n')
    if ctl is not None:
        rows += '| R12-KT-CTL | counter | ' + ctl + ' | probe launches-before=1 launches-after=2 |\n'
    return (rows
            + '| R12-KT-DEF | F12 | ' + definition + ' | No definition returned: ' + extra + ' |\n'
            + '| R12-KT-DIAG | errors | ' + diag + ' | No Kotlin diagnostic returned: missing |\n')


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
        self.assertIn('GREEN', arm('live', results(definition='PASS', diag='PASS', ctl='PASS'), 0, 1))

    def test_live_unproven_counter_is_not_a_product_red(self):
        # Run 48363730508: a 0-byte launches log in every arm. Until the counter is proved to move, that log is not
        # evidence that the app skipped the server, so the rows must not be judged as a feature failure.
        with self.assertRaises(AssertionError) as caught:
            arm('live', results(definition='FAIL', diag='FAIL', ctl='FAIL'), 0, 0)
        self.assertIn('counter is unproven', str(caught.exception))
        self.assertNotIn('both feature assertions', str(caught.exception))

    def test_live_without_a_control_row_is_refused(self):
        with self.assertRaises(AssertionError):
            arm('live', results(definition='PASS', diag='PASS'), 0, 1)

    def test_live_no_launch_rejected(self):
        with self.assertRaises(AssertionError):
            arm('live', results(definition='PASS', diag='PASS', ctl='PASS'), 0, 0)

    def test_live_no_launch_blames_the_launch_not_the_verdicts(self):
        # Run 48363730508 wrote both rows as FAIL for a leg whose launch counter is the only thing that says whether a
        # server existed. With no launch the rows are NO-SIGNAL, so the control must say that and not "both feature
        # assertions" - which reads as a product red for a leg that never reached the product.
        rows = ('| R12-KT-PRE | fixture | PASS | ok |\n'
                '| R12-KT-CTL | counter | PASS | probe launches-before=1 launches-after=2 |\n'
                '| R12-KT-DEF | F12 | MANUAL | NO-SIGNAL: the app never started a Kotlin server during this leg |\n'
                '| R12-KT-DIAG | errors | MANUAL | NO-SIGNAL: the app never started a Kotlin server during this leg |\n')
        with self.assertRaises(AssertionError) as caught:
            arm('live', rows, 0, 0)
        self.assertIn('never launched', str(caught.exception))
        self.assertIn('NO-SIGNAL', str(caught.exception))
        self.assertNotIn('both feature assertions', str(caught.exception))

    def test_live_no_launch_with_the_app_check_passing_is_a_product_red(self):
        # The counter is proved to move and the app's own check (RemoteLsp.kt:40) prints KP_OK, so the app had a server
        # to start and never asked for one. That is a finding about the app, not an unreachable subject.
        rows = ('| R12-KT-PRE | fixture | PASS | ok |\n'
                '| R12-KT-CTL | counter | PASS | probe launches-before=1 launches-after=2 app-check=KP_OK |\n'
                '| R12-KT-DEF | F12 | FAIL | the app never asked the server to start |\n'
                '| R12-KT-DIAG | errors | FAIL | the app never asked the server to start |\n')
        with self.assertRaises(AssertionError) as caught:
            arm('live', rows, 1, 1, 'KP_OK')
        self.assertIn('never asked the Kotlin server to start', str(caught.exception))
        self.assertIn('product reds', str(caught.exception))

    def test_live_no_launch_with_the_app_check_refusing_is_not_a_product_red(self):
        # The app would have refused to start a server at all (its check prints KP_MISSING), so this leg never offered
        # it one: the rows are NO-SIGNAL and the fix is the fixture, not the product.
        rows = ('| R12-KT-PRE | fixture | PASS | ok |\n'
                '| R12-KT-CTL | counter | PASS | probe launches-before=1 launches-after=2 app-check=KP_MISSING |\n'
                '| R12-KT-DEF | F12 | MANUAL | NO-SIGNAL: the server check would refuse to start it |\n'
                '| R12-KT-DIAG | errors | MANUAL | NO-SIGNAL: the server check would refuse to start it |\n')
        with self.assertRaises(AssertionError) as caught:
            arm('live', rows, 1, 1, 'KP_MISSING')
        self.assertIn('KP_MISSING', str(caught.exception))
        self.assertIn('NO-SIGNAL', str(caught.exception))
        self.assertNotIn('product reds', str(caught.exception))

    def test_live_launched_with_no_answer_is_a_product_red(self):
        with self.assertRaises(AssertionError) as caught:
            arm('live', results(definition='FAIL', diag='FAIL', ctl='PASS'), 0, 1)
        self.assertIn('both feature assertions', str(caught.exception))
        self.assertIn('launches 0->1', str(caught.exception))


if __name__ == '__main__':
    unittest.main()
