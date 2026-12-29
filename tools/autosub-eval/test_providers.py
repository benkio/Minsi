import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import providers
from providers import Word


class GeminiTest(unittest.TestCase):
    RESPONSE = {"steps": [{"type": "model_output", "content": [{"type": "text", "text": "Ciao mondo", "annotations": [
        {"type": "word_info", "text": "Ciao", "start_offset": "0.100s", "end_offset": "0.400s"},
        {"type": "other"},
        {"type": "word_info", "text": "mondo", "start_offset": "0.500s", "end_offset": "0.800s"}]}]}]}

    def test_parse(self):
        self.assertEqual(providers.parse_gemini(self.RESPONSE), [Word("Ciao", 0.1, 0.4), Word("mondo", 0.5, 0.8)])

    def test_request(self):
        mp3 = Path(tempfile.mkdtemp()) / "a.mp3"
        mp3.write_bytes(b"audio")
        seen = {}
        providers.gemini(mp3, api_key="g", post=lambda u, b, h: seen.update(body=b, headers=h) or self.RESPONSE)
        cfg = seen["body"]["generation_config"]["transcription_config"]
        self.assertEqual(cfg["mode"]["timestamp_granularities"], ["word"])
        self.assertEqual(cfg["language_codes"], ["it"])
        self.assertEqual(seen["headers"], {"x-goog-api-key": "g"})

    def test_missing_key_is_unavailable(self):
        with mock.patch.dict(os.environ, {}, clear=True), self.assertRaises(providers.Unavailable):
            providers.gemini("a.mp3")

    def test_no_words_is_an_error(self):
        with self.assertRaises(RuntimeError):
            providers.parse_gemini({"steps": []})


class WhisperCppTest(unittest.TestCase):
    def test_parse(self):
        doc = {"transcription": [{"text": " ciao", "offsets": {"from": 100, "to": 400}},
                                 {"text": " ", "offsets": {"from": 400, "to": 450}},
                                 {"text": " mondo", "offsets": {"from": 500, "to": 900}}]}
        self.assertEqual(providers.parse_whispercpp(doc), [Word("ciao", 0.1, 0.4), Word("mondo", 0.5, 0.9)])

    def test_word_probability_is_the_mean_token_probability(self):
        doc = {"transcription": [{"text": " ciao", "offsets": {"from": 0, "to": 400},
                                  "tokens": [{"text": " ci", "p": 0.5}, {"text": "ao", "p": 0.9}, {"text": "[_TT_20]", "p": 0.1}]}]}
        self.assertEqual(providers.parse_whispercpp(doc), [Word("ciao", 0.0, 0.4, 0.7)])

    def test_missing_model_is_unavailable(self):
        with mock.patch.dict(os.environ, {}, clear=True), self.assertRaises(providers.Unavailable):
            providers.local("a.mp3")

    def test_missing_binary_is_unavailable(self):
        def run(cmd, **kw):
            if cmd[0] == "whisper-cli":
                raise FileNotFoundError
        with self.assertRaises(providers.Unavailable):
            providers.local("a.mp3", whisper_model="m.bin", run=run)


class Json3Test(unittest.TestCase):
    DOC = {"events": [
        {"tStartMs": 10000, "dDurationMs": 2000, "segs": [{"utf8": "ciao"}, {"utf8": " mondo", "tOffsetMs": 800}]},
        {"tStartMs": 12000, "dDurationMs": 500},
        {"tStartMs": 20000, "dDurationMs": 1000, "segs": [{"utf8": "fuori"}]},
        {"tStartMs": 1000, "dDurationMs": 500, "segs": [{"utf8": "prima"}]},
    ]}

    def test_offsets_and_clip_window(self):
        words = providers.parse_json3(self.DOC, offset=10.0, duration=5.0)
        self.assertEqual(words, [Word("ciao", 0.0, 0.8), Word("mondo", 0.8, 2.0)])

    def test_no_known_source_is_unavailable(self):
        with self.assertRaises(providers.Unavailable):
            providers.ytdlp(None)

    def test_no_captions_is_unavailable(self):
        with self.assertRaises(providers.Unavailable):
            providers.ytdlp({"url": "https://example.invalid/v"}, run=lambda *a, **k: subprocess.CompletedProcess(a, 0))


if __name__ == "__main__":
    unittest.main()
