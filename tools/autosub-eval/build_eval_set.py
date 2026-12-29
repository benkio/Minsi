"""Build the autosub evaluation set from the Minsi corpus (issue #181).

  python3 -I tools/autosub-eval/build_eval_set.py ~/Mega/sBots ~/Dropbox/sBots

Writes tools/autosub-eval/out/eval-set.json (git-ignored: the corpus is private).
"""
import argparse
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import corpus  # noqa: E402


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("roots", nargs="+")
    ap.add_argument("--size", type=int, default=60)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--out", default=str(Path(__file__).resolve().parent / "out"))
    ap.add_argument("--include-non-minsi", action="store_true",
                    help="also sample clips whose encoder tag is not Minsi")
    args = ap.parse_args(argv)

    clips = corpus.scan(args.roots)
    pool = clips if args.include_non_minsi else [c for c in clips if c.minsi]
    sample = corpus.stratified_sample(pool, args.size, args.seed)
    vocabularies = corpus.build_vocabularies(pool, sample)
    path = corpus.write_eval_set(args.out, clips, sample, vocabularies, args.seed)

    print(f"corpus: {len(clips)} clips with transcript, {sum(c.minsi for c in clips)} tagged Minsi")
    print(f"sample: {len(sample)} -> {path}")
    for label, key in (("artist", lambda c: c.artist), ("bucket", lambda c: c.bucket)):
        print(f"  by {label}:", dict(sorted(Counter(map(key, sample)).items())))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
