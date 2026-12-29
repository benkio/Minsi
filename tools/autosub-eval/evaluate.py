"""Run the provider evaluation on the eval set and report accuracy (issue #184).

  python3 -I evaluate.py run VARIANT...     # transcribe every eval clip, cached in out/eval/<variant>/
  python3 -I evaluate.py report             # write report.md from the cache

Variants: gemini, local-small, local-small+vocab, local-turbo, local-turbo+vocab. Local ones need
whisper.cpp: run under `nix-shell -p whisper-cpp ffmpeg` with WHISPER_MODEL_DIR set to a folder holding
ggml-small.bin / ggml-large-v3-turbo.bin. Gemini needs GEMINI_API_KEY (free tier only).
Only free providers are used. Standard library only."""
import argparse
import json
import math
import os
import statistics
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import corpus  # noqa: E402
import providers  # noqa: E402

OUT = HERE / "out" / "eval"
LIGHT_EDITS = 3
VOCAB_WORDS = 60  # Whisper prompts are capped near 224 tokens


# --- metrics ---------------------------------------------------------------------------------

def edit_distance(ref, hyp):
    """Word-level Levenshtein distance."""
    row = list(range(len(hyp) + 1))
    for i, r in enumerate(ref, 1):
        prev, row[0] = row[0], i
        for j, h in enumerate(hyp, 1):
            prev, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, prev + (r != h))
    return row[-1]


def wer(ref, hyp):
    return edit_distance(ref, hyp) / len(ref) if ref else 0.0


def percentile(values, q):
    """Nearest-rank percentile, q in [0, 1]."""
    ordered = sorted(values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)]


def row_start_errors(row_starts, word_starts):
    """For each hand-labelled row start, the distance to the closest word start the provider gave:
    how well the provider's words can place a row, whatever the later row grouping does."""
    return [min(abs(w - r) for w in word_starts) for r in row_starts] if word_starts else []


def pearson(xs, ys):
    if len(xs) < 3 or statistics.pstdev(xs) == 0 or statistics.pstdev(ys) == 0:
        return None
    mx, my = statistics.fmean(xs), statistics.fmean(ys)
    return sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / (len(xs) * statistics.pstdev(xs) * statistics.pstdev(ys))


# --- running ---------------------------------------------------------------------------------

def vocab_prompt(eval_set, artist):
    words = (eval_set["vocabularies"].get(artist) or "").split(", ")[:VOCAB_WORDS]
    return ", ".join(w for w in words if w) or None


def transcribe(variant, clip, eval_set, log):
    if variant == "gemini":
        for attempt in range(1, 7):
            try:
                return providers.gemini(clip["mp3"])
            except RuntimeError as e:
                if "HTTP 429" not in str(e) and "HTTP 503" not in str(e):
                    raise
                wait = 15 * attempt
                log.append({"clip": clip["name"], "event": str(e)[:160], "wait_s": wait})
                time.sleep(wait)
        raise providers.Unavailable("rate limited after 6 attempts")
    kind, _, vocab = variant.partition("+")
    model = {"local-small": "ggml-small.bin", "local-turbo": "ggml-large-v3-turbo.bin"}[kind]
    prompt = vocab_prompt(eval_set, clip["artist"]) if vocab else None
    return providers.local(clip["mp3"], prompt=prompt, whisper_model=str(Path(os.environ["WHISPER_MODEL_DIR"]) / model))


def run(variants):
    eval_set = json.loads((HERE / "out" / "eval-set.json").read_text())
    for variant in variants:
        folder = OUT / variant
        folder.mkdir(parents=True, exist_ok=True)
        log = []
        started = time.time()
        for clip in eval_set["clips"]:
            target = folder / f"{clip['name']}.json"
            if target.exists():
                continue
            t0 = time.time()
            try:
                words = transcribe(variant, clip, eval_set, log)
                doc = {"words": [w.__dict__ for w in words], "seconds": round(time.time() - t0, 2)}
            except (providers.Unavailable, RuntimeError, OSError) as e:
                doc = {"error": str(e)[:300]}
            target.write_text(json.dumps(doc, ensure_ascii=False))
            print(variant, clip["name"], "error" if "error" in doc else f"{len(doc['words'])} words", flush=True)
        (folder / "_log.json").write_text(json.dumps({"rate_limit_events": log, "wall_s": round(time.time() - started, 1)}))


# --- reporting -------------------------------------------------------------------------------

def score(variant, eval_set, truth):
    per_clip, row_errors, failed = [], [], []
    for clip in eval_set["clips"]:
        f = OUT / variant / f"{clip['name']}.json"
        doc = json.loads(f.read_text()) if f.exists() else {"error": "not run"}
        if "error" in doc:
            failed.append(clip["name"])
            continue
        words = doc["words"]
        ref = clip["reference"].split()
        hyp = corpus.tokens(" ".join(w["text"] for w in words))
        probs = [w["prob"] for w in words if w.get("prob") is not None]
        per_clip.append({"name": clip["name"], "wer": wer(ref, hyp), "edits": edit_distance(ref, hyp),
                         "mean_prob": statistics.fmean(probs) if probs else None,
                         "min_prob": min(probs) if probs else None})
        if clip["name"] in truth:
            row_errors += row_start_errors([r["start"] for r in truth[clip["name"]]["rows"]], [w["start"] for w in words])
    return per_clip, row_errors, failed


def report():
    eval_set = json.loads((HERE / "out" / "eval-set.json").read_text())
    truth = {c["name"]: c for c in json.loads((HERE / "timing-truth.json").read_text())["clips"]}
    variants = sorted(p.name for p in OUT.iterdir() if p.is_dir())
    lines = ["| variant | clips scored | WER median | WER p90 | row-start err median | p90 | clips with <=3 edits | clips failed |",
             "|---|---|---|---|---|---|---|---|"]
    extra = []
    for v in variants:
        per_clip, errs, failed = score(v, eval_set, truth)
        if not per_clip:
            lines.append(f"| {v} | 0 | - | - | - | - | - | {len(failed)} |")
            continue
        wers = [c["wer"] for c in per_clip]
        light = sum(c["edits"] <= LIGHT_EDITS for c in per_clip) / len(per_clip)
        e50 = f"{percentile(errs, 0.5) * 1000:.0f} ms" if errs else "-"
        e90 = f"{percentile(errs, 0.9) * 1000:.0f} ms" if errs else "-"
        lines.append(f"| {v} | {len(per_clip)} | {percentile(wers, 0.5):.1%} | {percentile(wers, 0.9):.1%} | {e50} | {e90} | {light:.0%} | {len(failed)} |")
        with_prob = [c for c in per_clip if c["mean_prob"] is not None]
        if with_prob:
            r_mean = pearson([c["mean_prob"] for c in with_prob], [c["wer"] for c in with_prob])
            r_min = pearson([c["min_prob"] for c in with_prob], [c["wer"] for c in with_prob])
            extra.append(f"- {v}: correlation of a clip's mean word probability with its WER {r_mean:+.2f}, of its minimum word probability {r_min:+.2f} (negative = low confidence flags bad clips)" if r_mean is not None else f"- {v}: too few clips for a correlation")
        log = OUT / v / "_log.json"
        if log.exists():
            d = json.loads(log.read_text())
            extra.append(f"- {v}: {len(d['rate_limit_events'])} rate-limit retries, {d['wall_s']} s wall time for {len(eval_set['clips'])} clips")
    worst = []
    if variants:
        best = min(variants, key=lambda v: statistics.median([c["wer"] for c in score(v, eval_set, truth)[0]] or [9]))
        per_clip = sorted(score(best, eval_set, truth)[0], key=lambda c: -c["wer"])[:5]
        worst = [f"- {c['name']}: WER {c['wer']:.0%}, {c['edits']} word edits" for c in per_clip]
        worst.insert(0, f"Worst clips for the lowest-median-WER variant (`{best}`):")
    text = "\n".join(lines + ["", "Confidence signals and limits:"] + extra + [""] + worst) + "\n"
    notes = HERE / "report-notes.md"
    if notes.is_file():
        text += notes.read_text()
    (HERE / "report.md").write_text(text)
    print(text)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("command", choices=("run", "report"))
    ap.add_argument("variants", nargs="*")
    args = ap.parse_args(argv)
    if args.command == "run":
        run(args.variants)
    else:
        report()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
