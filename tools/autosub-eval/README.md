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

## Timing ground truth (#182)

`timing-truth.json`: when each subtitle row appears, for 15 clips (stratified, <= 45 s), read from the burned-in `*Gif.mp4` (the only timing reference, since subtitles are burned only into the Gif clips). Names and times only, no transcripts.

```
python3 -I tools/autosub-eval/label_timing.py            # candidates + timestamped contact sheets in out/timing/
python3 -I tools/autosub-eval/review_store.py NAME 0.3 1.2 4.0:3.1 ...   # rows read off the sheets
python3 -I tools/autosub-eval/label_timing.py --write    # out/reviewed.json -> timing-truth.json
```

- `timing.py` thresholds a thin per-clip band (`bands.json`, default bottom third) to the light outlined text and reports where the mask swaps. Colour, font, position and fps vary per clip, so the detector only proposes candidates.
- Each sheet holds the candidates plus one frame per second, stamped with the real PTS. A row seen on a candidate frame is precise to one frame (25-30 fps). A row first seen on a grid frame carries `lower_bound`: its start lies in `(lower_bound, start]`.
- Clips whose Gif has no clean minsi subtitles (text from the source video) are listed in `EXCLUDED` in `label_timing.py` and replaced by `REPLACEMENTS`.
- `timing-truth.json` was then **corrected by hand by the owner** on some clips (missed rows, shifted times) and is the source of truth. `--write` refuses to overwrite it without `--force`.
- Rows were first read **by eye by an AI**, not by the owner. Rows shorter than 1 s with no candidate could be missed, so spot-check the file before relying on it. Times are on the Gif timeline.
