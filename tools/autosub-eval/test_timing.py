import json
import tempfile
import unittest
from pathlib import Path

import label_timing
import timing


def sample(t, pixels):
    """(time, mask, pixel count) for a mask given as an int."""
    return t, pixels, pixels.bit_count()


A = (1 << 60) - 1          # 60 pixels
B = ((1 << 60) - 1) << 80  # 60 other pixels


class RowStartsTest(unittest.TestCase):
    def test_text_appearing_after_blank(self):
        s = [sample(0.0, 0), sample(0.1, 0), sample(0.2, A), sample(0.3, A), sample(0.4, A)]
        self.assertEqual(timing.row_starts(s), [0.2])

    def test_swap_between_rows(self):
        s = [sample(0.0, A), sample(0.1, A), sample(0.2, B), sample(0.3, B), sample(0.4, B)]
        self.assertEqual(timing.row_starts(s), [0.0, 0.2])

    def test_one_frame_flicker_is_not_a_start(self):
        s = [sample(0.0, A), sample(0.1, B), sample(0.2, A), sample(0.3, A), sample(0.4, A)]
        self.assertNotIn(0.1, timing.row_starts(s))

    def test_text_at_first_frame_starts_at_zero(self):
        s = [sample(0.0, A), sample(0.1, A), sample(0.2, A)]
        self.assertEqual(timing.row_starts(s), [0.0])


class BuildTruthTest(unittest.TestCase):
    def test_rows_and_bounds(self):
        with tempfile.TemporaryDirectory() as d:
            out = Path(d)
            (out / "x.json").write_text(json.dumps({"name": "x", "gif_duration": 5.0, "starts": []}))

            class C:
                name = "x"

            truth = label_timing.build_truth([C()], {"x": [[0.5, None], [2.0, 1.0]]}, out)
        self.assertEqual(truth, [{"name": "x", "gif_duration": 5.0,
                                  "rows": [{"start": 0.5, "lower_bound": None}, {"start": 2.0, "lower_bound": 1.0}]}])


if __name__ == "__main__":
    unittest.main()
