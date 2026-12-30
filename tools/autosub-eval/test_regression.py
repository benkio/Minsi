import json
import tempfile
import unittest
from pathlib import Path

import regression

CLIP = {"name": "abar_Test", "duration": 5.2, "reference": "ciao a tutti", "mp3": ""}


def row(text, start_ms, confidence=None):
    r = {"subtitle": {"videoPosition": {"start": start_ms, "end": start_ms + 500}, "value": text}}
    if confidence is not None:
        r["confidence"] = confidence
    return r


class RequestTest(unittest.TestCase):
    def test_state_is_the_ui_request_for_an_uploaded_file(self):
        s = regression.state_for(CLIP)
        self.assertEqual(s["source"], "LocalFile")
        self.assertEqual(s["cutVideo"], {"start": 0, "end": 5200})
        self.assertEqual(s["filename"], "abar_Test")
        self.assertTrue(s["uploadLocalFile"])

    def test_multipart_carries_the_file_field(self):
        body, ctype = regression.multipart("file", "a.mp3", b"DATA")
        self.assertIn(b'name="file"; filename="a.mp3"', body)
        self.assertIn(b"DATA", body)
        self.assertTrue(ctype.startswith("multipart/form-data; boundary="))


class DraftRowsTest(unittest.TestCase):
    def setUp(self):
        f = Path(tempfile.mkdtemp()) / "a.mp3"
        f.write_bytes(b"x")
        self.clip = dict(CLIP, mp3=str(f))

    def test_returns_the_rows(self):
        rows = [row("ciao a tutti", 0)]
        got = regression.draft_rows("http://h", self.clip, post=lambda u, b: (200, json.dumps({"rows": rows})),
                                    send_file=lambda u, n, d: (200, "{}"), wait=lambda s: None, prepare=lambda p: b"x")
        self.assertEqual(got, rows)

    def test_retries_once_on_a_provider_failure(self):
        answers = iter([(502, "rate limit"), (200, json.dumps({"rows": []}))])
        waits = []
        got = regression.draft_rows("http://h", self.clip, post=lambda u, b: next(answers),
                                    send_file=lambda u, n, d: (200, "{}"), wait=waits.append, prepare=lambda p: b"x")
        self.assertEqual(got, [])
        self.assertEqual(waits, [15])

    def test_gives_up_after_the_retry_and_on_other_errors(self):
        for status in (502, 400, 422):
            with self.assertRaises(regression.DraftError):
                regression.draft_rows("http://h", self.clip, post=lambda u, b, s=status: (s, "no"),
                                      send_file=lambda u, n, d: (200, "{}"), wait=lambda s: None, prepare=lambda p: b"x")

    def test_upload_failure_is_an_error(self):
        with self.assertRaises(regression.DraftError):
            regression.draft_rows("http://h", self.clip, send_file=lambda u, n, d: (400, "Unsafe"), wait=lambda s: None, prepare=lambda p: b"x")


class ScoringTest(unittest.TestCase):
    def test_exact_draft_has_no_edits_and_row_starts_are_compared_in_seconds(self):
        s = regression.score_clip(CLIP, [row("Ciao a", 0), row("tutti.", 700)], [{"start": 0.0}, {"start": 0.6}], [0.0, 0.35, 0.7])
        self.assertEqual((s["edits"], s["wer"]), (0, 0.0))
        # gated: the nearest provider word start; reported: the nearest draft row start (0.6 s label vs a 0.7 s row)
        self.assertEqual([round(e, 3) for e in s["row_errors"]], [0.0, 0.1])
        self.assertEqual([round(e, 3) for e in s["draft_row_errors"]], [0.0, 0.1])
        self.assertEqual(regression.score_clip(CLIP, [row("ciao", 0)], [{"start": 0.0}], [0.0, 0.3])["row_errors"], [0.0])

    def test_coarse_rows_do_not_fail_the_word_based_row_start(self):
        s = regression.score_clip(CLIP, [row("ciao a tutti", 0)], [{"start": 0.0}, {"start": 0.35}], [0.0, 0.35])
        self.assertEqual(s["row_errors"], [0.0, 0.0])
        self.assertEqual([round(e, 2) for e in s["draft_row_errors"]], [0.0, 0.35])

    def test_rows_over_the_subtitle_limit_are_counted_unless_one_word(self):
        long_text = "word " * 7
        self.assertEqual(regression.too_long([row(long_text.strip(), 0), row("x" * 40, 0), row("ok", 0)]), 1)

    def test_flags_low_confidence_rows(self):
        s = regression.score_clip(CLIP, [row("ciao", 0, 0.4), row("a tutti", 600, 0.9), row("x", 900)])
        self.assertEqual(s["low_confidence_rows"], 1)

    def test_summary_and_checks(self):
        good = [{"wer": 0.0, "edits": 0, "row_errors": [0.1]}, {"wer": 0.1, "edits": 2, "row_errors": [0.2]}]
        s = regression.summarize(good)
        self.assertEqual((s["wer_median"], s["light_share"]), (0.0, 1.0))
        self.assertTrue(all(ok for _, ok, _ in regression.checks(s, regression.summarize([dict(g, row_errors=[]) for g in good]))))

    def test_checks_fail_on_the_gate_and_on_a_regression(self):
        bad = regression.summarize([{"wer": 0.5, "edits": 9, "row_errors": [0.9], "too_long_rows": 0}] * 3)
        failed = [label for label, ok, _ in regression.checks(bad, regression.summarize([{"wer": 0.0, "edits": 0, "row_errors": []}])) if not ok]
        self.assertEqual(len(failed), 6)  # 2 gate + 2 row-start + 2 vs P0.4 (the 30-character check holds)

    def test_no_clips_has_no_summary(self):
        self.assertIsNone(regression.summarize([]))


if __name__ == "__main__":
    unittest.main()
