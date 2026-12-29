"""Candidate row-start times for ~15 evaluation clips (issue #182).

  python3 -I tools/autosub-eval/label_timing.py            # detect + contact sheets into out/timing/
  python3 -I tools/autosub-eval/label_timing.py --write    # write timing-truth.json from out/reviewed.json

Review out/timing/<clip>.sheetN.png (timestamped frames), store the rows read by eye with
review_store.py (out/reviewed.json), then run with --write.
"""
import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import corpus  # noqa: E402
import timing  # noqa: E402

MAX_SECONDS = 45.0
SHEET_TILES = 30


def gif_of(clip):
    return Path(clip["mp3"]).with_name(clip["name"] + "Gif.mp4")


# Clips dropped after review: their Gif has no clean minsi-made subtitles to read.
EXCLUDED = {"abar_Peccati": "text is part of the source video, not minsi subtitles",
            "abar_MedioevoEpocaViolenta": "text is part of the source video, not minsi subtitles"}
# Drawn from the same pool of usable clips to replace them (picked by hand after checking the Gif).
REPLACEMENTS = ["sgar_SchiumaDaBarbaCatullo", "sgar_SonoUnTerroristaCocaCola"]


def choose(eval_set, size, seed):
    """The stratified sample of `size` clips, with EXCLUDED clips swapped for REPLACEMENTS."""
    clips = [corpus.Clip(**{k: c[k] for k in corpus.Clip.__dataclass_fields__}) for c in eval_set["clips"]]
    usable = [c for c in clips if c.duration <= MAX_SECONDS and Path(c.mp3).with_name(c.name + "Gif.mp4").is_file()]
    picked = [c for c in corpus.stratified_sample(usable, size, seed) if c.name not in EXCLUDED]
    return picked + [c for c in usable if c.name in REPLACEMENTS]


TRUTH_HEADER = {
    "source": "burned-in *Gif.mp4 subtitles: detector candidates plus a 1 s frame grid, checked by eye (by an AI, not the owner)",
    "unit": "seconds on the Gif timeline (Gif and mp3 durations can differ by ~0.05 s)",
    "resolution_s": 0.04,
    "row": "start = first frame the row was seen; lower_bound = null when the preceding candidate frame "
           "shows the row is absent (start precise to one frame), else the true start is in (lower_bound, start]",
    "limits": "rows shorter than 1 s with no detector candidate could be missed; clips may start with text at 0.0",
}


def build_truth(clips, reviewed, out):
    """Reviewed rows per clip as [[start, lower_bound|None], ...]; names and times only, no transcripts."""
    result = []
    for c in clips:
        rows = reviewed[c.name]
        gif_duration = json.loads((out / f"{c.name}.json").read_text())["gif_duration"]
        result.append({"name": c.name, "gif_duration": gif_duration,
                       "rows": [{"start": s, "lower_bound": lo} for s, lo in rows]})
    return result


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--size", type=int, default=15)
    ap.add_argument("--seed", type=int, default=2)
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--force", action="store_true", help="overwrite timing-truth.json (it holds hand corrections)")
    args = ap.parse_args(argv)
    out = HERE / "out" / "timing"
    out.mkdir(parents=True, exist_ok=True)

    if args.write:
        if (HERE / "timing-truth.json").exists() and not args.force:
            sys.exit("timing-truth.json exists and holds hand corrections; pass --force to regenerate it")
        eval_set = json.loads((HERE / "out" / "eval-set.json").read_text())
        reviewed = json.loads((HERE / "out" / "reviewed.json").read_text())
        clips = build_truth(choose(eval_set, args.size, args.seed), reviewed, out)
        (HERE / "timing-truth.json").write_text(json.dumps(TRUTH_HEADER | {"clips": clips}, indent=2) + "\n")
        print(f"wrote timing-truth.json with {len(clips)} clips")
        return 0

    eval_set = json.loads((HERE / "out" / "eval-set.json").read_text())
    bands_file = HERE / "bands.json"  # per clip subtitle band (top, bottom) as height fractions, set by eye
    bands = json.loads(bands_file.read_text()) if bands_file.is_file() else {}
    for c in choose(eval_set, args.size, args.seed):
        gif = str(Path(c.mp3).with_name(c.name + "Gif.mp4"))
        starts = timing.detect(gif, tuple(bands.get(c.name, timing.DEFAULT_BAND)))
        (out / f"{c.name}.json").write_text(json.dumps(
            {"name": c.name, "gif_duration": round(corpus.probe(gif)[0], 3), "starts": starts}, indent=2))
        # Detector candidates plus one frame per second (to catch rows the detector missed), in time order.
        grid = [float(t) for t in range(int(corpus.probe(gif)[0]) + 1)]
        times = sorted(set(starts) | set(grid))
        for part, i in enumerate(range(0, len(times), SHEET_TILES)):
            timing.contact_sheet(gif, times[i:i + SHEET_TILES], str(out / f"{c.name}.sheet{part}.png"), cols=6, width=320)
        print(c.name, len(starts), "rows")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
