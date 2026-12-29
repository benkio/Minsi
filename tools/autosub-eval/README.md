# autosub-eval

Offline evaluation of automatic draft subtitles (milestone "Auto subtitles"). Lives outside the Docker build context and is never part of the app. The corpus and everything derived from it stay local (`out/` is git-ignored).

## Build the evaluation set (#181)

```
python3 -I tools/autosub-eval/build_eval_set.py ~/Mega/sBots ~/Dropbox/sBots
```

- Pairs every `*.mp3` with its sibling `*.md` transcript.
- Keeps clips whose `encoder` tag starts with `Minsi` (made through minsi). `--include-non-minsi` lifts that filter.
- Samples 60 clips (`--size`, `--seed`), round-robin over artist x duration bucket (short <15 s, mid 15-60 s, long >=60 s) so every artist and bucket is represented. Small cells run out, which is why some buckets stay thin.
- `reference` is the transcript passed through `normalise` (lowercase, punctuation and apostrophes as spaces).
- Builds a vocabulary prompt per artist (names, catchphrases) from the clips **not** in the sample, so prompts never leak the answers.

Output: `out/eval-set.json`. Tests: `cd tools/autosub-eval && python3 -I -m unittest`.
