| variant | clips scored | WER median | WER p90 | row-start err median | p90 | clips with <=3 edits | clips failed |
|---|---|---|---|---|---|---|---|
| gemini | 59 | 5.3% | 36.8% | 67 ms | 160 ms | 69% | 1 |
| local-small | 60 | 11.8% | 66.7% | 80 ms | 393 ms | 60% | 0 |
| local-small+vocab | 60 | 14.8% | 56.2% | 67 ms | 400 ms | 55% | 0 |
| local-turbo | 60 | 5.2% | 35.0% | 120 ms | 440 ms | 72% | 0 |
| local-turbo+vocab | 60 | 4.0% | 37.5% | 73 ms | 373 ms | 72% | 0 |

Confidence signals and limits:
- gemini: 1 rate-limit retries, 177.4 s wall time for 60 clips
- local-small: correlation of a clip's mean word probability with its WER -0.26, of its minimum word probability -0.04 (negative = low confidence flags bad clips)
- local-small: 0 rate-limit retries, 59.8 s wall time for 60 clips
- local-small+vocab: correlation of a clip's mean word probability with its WER -0.23, of its minimum word probability -0.21 (negative = low confidence flags bad clips)
- local-small+vocab: 0 rate-limit retries, 61.4 s wall time for 60 clips
- local-turbo: correlation of a clip's mean word probability with its WER -0.49, of its minimum word probability -0.39 (negative = low confidence flags bad clips)
- local-turbo: 0 rate-limit retries, 80.2 s wall time for 60 clips
- local-turbo+vocab: correlation of a clip's mean word probability with its WER -0.58, of its minimum word probability -0.43 (negative = low confidence flags bad clips)
- local-turbo+vocab: 0 rate-limit retries, 84.6 s wall time for 60 clips

Worst clips for the lowest-median-WER variant (`local-turbo+vocab`):
- rphjb_Accordana: WER 200%, 4 word edits
- pino_NonValiNiente: WER 87%, 59 word edits
- sgar_SgarbiVSMughini: WER 87%, 90 word edits
- pino_MessaggioRollingStones: WER 48%, 47 word edits
- orl_MusealeNoCommerciale: WER 43%, 3 word edits

## Reading the numbers

Gate thresholds from #185 (my proposal, not changed after the run): median WER <= 12%, p90 <= 25%; row-start error median <= 250 ms, p90 <= 500 ms; >= 60% of clips with <= 3 word changes.

| variant | median WER | p90 WER | row-start median | row-start p90 | <=3 edits |
|---|---|---|---|---|---|
| gemini | pass | **fail (36.8%)** | pass | pass | pass |
| local-turbo | pass | **fail (35.0%)** | pass | pass | pass |
| local-turbo+vocab | pass | **fail (37.5%)** | pass | pass | pass |
| local-small(+vocab) | pass | fail | pass | pass | borderline (55-60%) |

No variant meets every threshold: all fail the p90 WER one. The failures are concentrated:
- About 10-11 of 60 clips are above 25% WER for the best variants, and the three best variants share most of them.
- Long clips (>= 60 s, 7 clips) have p90 WER of 86-92%, mid clips 25-35%, short clips 29-43%; short clips have the highest p90 only because a 3-word clip with one error is already 33%.
- Part of the error is the reference, not the model: the `.md` files are what the author chose to write (edited, shortened, sometimes different words), e.g. 3 of the clips above 25% WER need <= 3 word edits. `rphjb_Accordana` has a 2-word reference over ~12 s of mostly non-speech: Gemini returned no words, whisper produced extra words.

Caveats: row-start error is the distance from each hand-labelled row start to the nearest word start the provider gave (row grouping, #188, is not built yet), over 15 clips and 148 rows whose labels are only partly owner-reviewed. WER is on normalised text against the transcripts in the `.md` files. Confidence: whisper's mean word probability correlates with a clip's WER at -0.49 to -0.58 for turbo (a usable "review this one" flag); Gemini gives no confidence value. Gemini's free tier needed one retry in 60 requests (HTTP 503, 15 s wait), 177 s for 25 min of audio. Whisper `small` is clearly worse than `large-v3-turbo`; the vocabulary prompt helped turbo (median 5.2% -> 4.0%) and hurt small. The local runs were on CPU/Metal of this machine, with whisper.cpp 1.9.5 via nix-shell and no network.

## Decision (#185)

The gate failed as written (p90 WER). The owner chose to proceed with an explicit override: drafts only for clips of at most 25 s, gate = median WER <= 12% and >= 60% (>= 85% under the cap) of clips needing <= 3 edits, p90 WER dropped, low-confidence rows flagged. Default provider gemini (free, remote), local whisper.cpp opt-in. Full text in issue #185.
