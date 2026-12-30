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

## Provider adapters (#183)

`providers.py`: every adapter returns `list[Word(text, start, end)]` on the clip's own timeline (the interface the feature will reuse). Offline unit tests: `python3 -I -m unittest`.

```
GEMINI_API_KEY=...     python3 -I providers.py gemini clip.mp3
WHISPER_MODEL=ggml-large-v3.bin python3 -I providers.py local clip.mp3
python3 -I providers.py ytdlp NAME --sources sources.json   # {NAME: {"url", "start", "duration"}}
```

- OpenRouter is not used: audio requests need a paid balance (HTTP 402, at least $0.50), even for its free model.
- `gemini`: **verified live.** Gemini Transcribe 1, verbatim mode with word timestamps, free tier only: use a key without billing enabled so it cannot charge (Google may use free-tier content to improve its products). Custom vocabulary cannot be combined with word timestamps, so no prompt.
- `local`: whisper.cpp (`whisper-cli`), one word per segment. **Verified live** with `nix-shell -p whisper-cpp ffmpeg` and `ggml-small.bin` (`WHISPER_MODEL=...`).
- `ytdlp`: YouTube captions, only for clips with a known source video. The corpus tags carry no source URL, so the owner supplies `sources.json`; without an entry the adapter reports `unavailable`.
- A provider that cannot handle a clip raises `Unavailable` (no key, no source, tool missing), which the evaluation (#184) records as "not run" rather than a failure.

## Evaluation run (#184)

```
nix-shell -p whisper-cpp ffmpeg --run "WHISPER_MODEL_DIR=~/models python3 -I tools/autosub-eval/evaluate.py run local-small local-turbo+vocab"
GEMINI_API_KEY=... python3 -I tools/autosub-eval/evaluate.py run gemini
python3 -I tools/autosub-eval/evaluate.py report     # -> report.md
```

Results and the gate comparison are in `report.md`. Per-clip outputs stay in `out/eval/` (git-ignored). Free providers only.

## Regression check of the shipped feature (#192)

`regression.py` re-runs the evaluation through the **shipped service** (provider, parser, row grouping), not the Python adapters. It is manual (not CI): it needs the private corpus (`out/eval-set.json`), ffmpeg on PATH and the provider's key.

```
# terminal 1: the service (a free port; 8876 may be the Docker container)
cd backend && MINSI_PORT=8899 MINSI_GEMINI_API_KEY="$(cat ~/temp/geminiapi.txt)" npx spago run
# terminal 2
python3 -I tools/autosub-eval/regression.py --url http://localhost:8899 [--provider gemini] [--limit 3] [--clip NAME]
```

- Takes the eval clips of at most 25 s (the cap), uploads each as an audio-only mp4 (the corpus mp3s carry cover art that the video cut cannot encode), selects the provider with `POST /autosubProvider` and asks `POST /autosub` for the draft, one clip at a time with a pause for the free-tier rate limit (one retry on a 502).
- Scores the draft text against the `.md` reference (WER, word edits). Row-start error is gated as in P0.4, against the nearest provider **word** start (taken from the cached P0.4 words: the shipped service answers with rows only), because the hand-labelled rows are shorter than the draft rows; the distance to the draft's own row starts is reported but not gated. Also checks that no draft row passes the 30-character subtitle limit.
- Checks the gate recorded in #185 (median WER <= 12%, >= 85% of clips with <= 3 edits, row-start median <= 250 ms and p90 <= 500 ms) and compares with the cached P0.4 gemini run on the same clips (fails when the median WER is more than 2 points worse or the <= 3-edit share more than 5 points lower).
- Writes `out/regression/<provider>/` and `out/regression/<provider>-report.md`; exits 1 when a check fails. Offline tests: `python3 -I -m unittest`.
