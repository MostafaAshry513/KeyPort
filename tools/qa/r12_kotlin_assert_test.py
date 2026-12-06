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

    def test_live(self):
        self.assertIn('GREEN', arm('live', results(definition='PASS', diag='PASS'), 0, 1))

    def test_live_no_launch_rejected(self):
        with self.assertRaises(AssertionError):
            arm('live', results(definition='PASS', diag='PASS'), 0, 0)


if __name__ == '__main__':
    unittest.main()
