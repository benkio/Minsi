import unittest

import evaluate


class MetricsTest(unittest.TestCase):
    def test_edit_distance(self):
        self.assertEqual(evaluate.edit_distance("a b c".split(), "a b c".split()), 0)
        self.assertEqual(evaluate.edit_distance("a b c".split(), "a x c".split()), 1)
        self.assertEqual(evaluate.edit_distance("a b c".split(), "a c".split()), 1)
        self.assertEqual(evaluate.edit_distance("a".split(), "a b c".split()), 2)
        self.assertEqual(evaluate.edit_distance([], ["a"]), 1)

    def test_wer(self):
        self.assertEqual(evaluate.wer("a b c d".split(), "a b c x".split()), 0.25)
        self.assertEqual(evaluate.wer([], []), 0.0)

    def test_percentile_nearest_rank(self):
        values = list(range(1, 11))
        self.assertEqual(evaluate.percentile(values, 0.5), 5)
        self.assertEqual(evaluate.percentile(values, 0.9), 9)
        self.assertEqual(evaluate.percentile([7], 0.9), 7)

    def test_row_start_errors(self):
        self.assertEqual(evaluate.row_start_errors([1.0, 3.0], [0.9, 2.5, 4.0]), [0.09999999999999998, 0.5])
        self.assertEqual(evaluate.row_start_errors([1.0], []), [])

    def test_pearson(self):
        self.assertAlmostEqual(evaluate.pearson([1, 2, 3], [2, 4, 6]), 1.0)
        self.assertIsNone(evaluate.pearson([1, 1, 1], [1, 2, 3]))


if __name__ == "__main__":
    unittest.main()
