import unittest
from collections import Counter

import corpus
from corpus import Clip


def clip(artist, name, bucket, minsi=True):
    return Clip(artist, "x", name, f"/{artist}/{name}.mp3", f"/{artist}/{name}.md", 1.0, bucket, minsi)


class Normalise(unittest.TestCase):
    def test_case_punctuation_apostrophes(self):
        self.assertEqual(corpus.normalise("Con l'aria del superiore, tu non sei!"), "con l aria del superiore tu non sei")
        self.assertEqual(corpus.normalise("L\u2019uomo \u00e8 \u201ccattivo\u201d \u2014 davvero?"), "l uomo \u00e8 cattivo davvero")

    def test_apostrophe_variants_agree(self):
        self.assertEqual(corpus.normalise("un po' di"), corpus.normalise("un po\u2019 di"))

    def test_underscore_and_whitespace(self):
        self.assertEqual(corpus.normalise("  a_b \n c "), "a b c")


class Buckets(unittest.TestCase):
    def test_edges(self):
        self.assertEqual([corpus.duration_bucket(x) for x in (0, 14.99, 15, 59.9, 60, 300)],
                         ["short", "short", "mid", "mid", "long", "long"])


class Sampling(unittest.TestCase):
    def pool(self):
        return [clip(a, f"{a}{b}{i}", b) for a in "AB" for b in ("short", "mid", "long") for i in range(10)]

    def test_covers_every_cell_and_is_deterministic(self):
        first = corpus.stratified_sample(self.pool(), 12, seed=3)
        self.assertEqual(first, corpus.stratified_sample(self.pool(), 12, seed=3))
        self.assertEqual(Counter((c.artist, c.bucket) for c in first), Counter({(a, b): 2 for a in "AB" for b in ("short", "mid", "long")}))

    def test_small_cells_run_out_without_error(self):
        pool = [clip("A", "a1", "short"), clip("B", "b1", "long"), clip("B", "b2", "long")]
        self.assertEqual(len(corpus.stratified_sample(pool, 10)), 3)


class Vocabulary(unittest.TestCase):
    def test_names_first_and_common_words_dropped(self):
        texts = {"A": ["Ho visto Caravaggio ieri. Caravaggio dipingeva sempre bene sempre bene."],
                 "B": ["Sempre bene tutti sempre bene."]}
        words = corpus.distinctive_words(texts, "A")
        self.assertEqual(words[0], "Caravaggio")
        self.assertNotIn("sempre", words)

    def test_prompt_respects_cap(self):
        self.assertEqual(corpus.vocabulary_prompt(["abc", "def", "ghi"], max_chars=8), "abc, def")

    def test_held_out_clips_do_not_leak(self):
        import tempfile, pathlib
        with tempfile.TemporaryDirectory() as d:
            clips = []
            for name, text in (("keep", "Zorbonzo Zorbonzo parla."), ("held", "Quibbleflap Quibbleflap parla.")):
                p = pathlib.Path(d, name + ".md"); p.write_text(text, encoding="utf-8")
                clips.append(Clip("A", "x", name, str(p.with_suffix(".mp3")), str(p), 1.0, "short", True))
            vocab = corpus.build_vocabularies(clips, [clips[1]])["A"]
            self.assertIn("Zorbonzo", vocab)
            self.assertNotIn("Quibbleflap", vocab)


if __name__ == "__main__":
    unittest.main()
