"""Regression check of the shipped feature against the P0.4 evaluation (issue #192).

Manual script, not CI: it needs the private corpus (`out/eval-set.json`, built by build_eval_set.py), a
running Minsi service with the provider's key, and for gemini its free-tier quota. It sends every eval clip
of at most the length cap to the real `POST /autosub` (upload the mp3, then ask for the draft), so it scores
the shipped code (provider, parser, row grouping), not the Python adapters. It compares with the P0.4 gemini
run cached in `out/eval/gemini` and with the gate recorded in #185.

  # terminal 1: the service, from the repository root
  cd backend && MINSI_PORT=8876 MINSI_GEMINI_API_KEY="$(cat ~/temp/geminiapi.txt)" npx spago run
  # terminal 2
  python3 -I tools/autosub-eval/regression.py [--url http://localhost:8876] [--provider gemini] [--limit N]

Writes `out/regression/<provider>/` (per-clip rows) and `out/regression/<provider>-report.md`. The exit
status is 1 when a check fails. Standard library only."""
import argparse
import json
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import corpus  # noqa: E402
import evaluate  # noqa: E402

OUT = HERE / "out" / "regression"
CAP_SECONDS = 25
LIGHT_EDITS = evaluate.LIGHT_EDITS
# Gate recorded in #185 (replaces the p90 WER rule): median WER, share of clips needing few edits
# under the cap, and the P0.1 row-start error limits.
GATE = {"wer_median": 0.12, "light_share": 0.85, "row_median_ms": 250, "row_p90_ms": 500}
# A run counts as a regression against the cached P0.4 run when it is clearly worse.
TOLERANCE = {"wer_median": 0.02, "light_share": 0.05}


# --- http (injectable in tests) -------------------------------------------------------------------

def multipart(field, filename, data):
    boundary = uuid.uuid4().hex
    body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"{field}\"; filename=\"{filename}\"\r\n"
            f"Content-Type: application/octet-stream\r\n\r\n").encode() + data + f"\r\n--{boundary}--\r\n".encode()
    return body, f"multipart/form-data; boundary={boundary}"


def _send(req, timeout=300):
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(errors="replace")


def post_json(url, body):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST", headers={"Content-Type": "application/json"})
    return _send(req)


def upload(url, filename, data):
    body, content_type = multipart("file", filename, data)
    return _send(urllib.request.Request(url, data=body, method="POST", headers={"Content-Type": content_type}))


def audio_only(mp3):
    """The corpus mp3s carry cover art, which the service's video cut cannot encode; real clips are
    videos, so upload the sound alone as an mp4 (needs ffmpeg on PATH)."""
    with tempfile.TemporaryDirectory() as d:
        out = Path(d) / "a.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-i", str(mp3), "-vn", "-c:a", "aac", str(out)], check=True)
        return out.read_bytes()


# --- the request the UI sends --------------------------------------------------------------------

def state_for(clip):
    """The same JSON the UI posts for a clip uploaded as a local file, cut over its whole length."""
    return {"cutVideo": {"start": 0, "end": int(clip["duration"] * 1000)}, "source": "LocalFile", "filename": clip["name"],
            "reverseLoop": False, "loopbackSpeed": 1, "uploadLocalFile": True, "artist": "Regression Check",
            "title": "Autosub regression", "subtitles": [], "shiftVideoSync": 0}


class DraftError(Exception):
    pass


def draft_rows(base, clip, post=post_json, send_file=upload, wait=time.sleep, retry_after=15, prepare=audio_only):
    """Uploads the clip and returns the draft rows from the service (one retry on a provider failure,
    which on the free tier is usually a rate limit)."""
    status, text = send_file(f"{base}/upload", f"{clip['name']}.mp4", prepare(clip["mp3"]))
    if status != 200:
        raise DraftError(f"upload HTTP {status}: {text[:200]}")
    for attempt in (1, 2):
        status, text = post(f"{base}/autosub", state_for(clip))
        if status == 200:
            return json.loads(text)["rows"]
        if status == 502 and attempt == 1:
            wait(retry_after)
            continue
        raise DraftError(f"autosub HTTP {status}: {text[:200]}")


# --- scoring ----------------------------------------------------------------------------------------

def draft_text(rows):
    return " ".join(r["subtitle"]["value"] for r in rows)


def row_starts(rows):
    """Row starts in seconds (the service answers in ms)."""
    return [r["subtitle"]["videoPosition"]["start"] / 1000 for r in rows]


MAX_ROW_CHARS = 30  # the subtitle text limit Apply enforces


def too_long(rows):
    """Rows over the subtitle limit; a single word longer than the limit cannot be split and does not count."""
    return sum(1 for r in rows if len(r["subtitle"]["value"]) > MAX_ROW_CHARS and " " in r["subtitle"]["value"])


def score_clip(clip, rows, truth_rows=None, word_starts=None):
    """`word_starts`: the provider's word starts for the clip (the cached P0.4 run, seconds). Row-start
    error is measured against them as in P0.4, which says how well timing is placed. `draft_row_errors`
    measures against the draft's own row starts: that mostly reflects how coarsely rows are grouped
    (the human labels are shorter than the draft rows), so it is reported, not gated."""
    ref = clip["reference"].split()
    hyp = corpus.tokens(draft_text(rows))
    labels = [r["start"] for r in truth_rows] if truth_rows else []
    return {"name": clip["name"], "wer": evaluate.wer(ref, hyp), "edits": evaluate.edit_distance(ref, hyp), "rows": len(rows),
            "low_confidence_rows": sum(1 for r in rows if r.get("confidence") is not None and r["confidence"] < 0.5),
            "too_long_rows": too_long(rows),
            "row_errors": evaluate.row_start_errors(labels, word_starts) if labels and word_starts else [],
            "draft_row_errors": evaluate.row_start_errors(labels, row_starts(rows)) if labels else []}


def cached_word_starts(name, variant="gemini"):
    f = evaluate.OUT / variant / f"{name}.json"
    doc = json.loads(f.read_text()) if f.exists() else {}
    return [w["start"] for w in doc.get("words", [])]


def summarize(scored):
    """Median WER, share of clips needing at most LIGHT_EDITS edits, and the row-start errors (ms)."""
    if not scored:
        return None
    errors = [e for s in scored for e in s["row_errors"]]
    draft = [e for s in scored for e in s.get("draft_row_errors", [])]
    return {"clips": len(scored),
            "too_long_rows": sum(s.get("too_long_rows", 0) for s in scored),
            "draft_row_median_ms": evaluate.percentile(draft, 0.5) * 1000 if draft else None,
            "draft_row_p90_ms": evaluate.percentile(draft, 0.9) * 1000 if draft else None,
            "wer_median": evaluate.percentile([s["wer"] for s in scored], 0.5),
            "light_share": sum(s["edits"] <= LIGHT_EDITS for s in scored) / len(scored),
            "row_median_ms": evaluate.percentile(errors, 0.5) * 1000 if errors else None,
            "row_p90_ms": evaluate.percentile(errors, 0.9) * 1000 if errors else None,
            "row_labels": len(errors)}


def baseline_scored(eval_set, truth, names, variant="gemini"):
    """The cached P0.4 run restricted to the clips of this run (those within the cap)."""
    per_clip, row_errors, _ = evaluate.score(variant, eval_set, truth)
    keep = [c for c in per_clip if c["name"] in names]
    return [dict(c, row_errors=[]) for c in keep]


def checks(summary, baseline):
    """(label, passed, detail) for the #185 gate and for the comparison with the P0.4 run."""
    out = [("median WER <= 12% (gate)", summary["wer_median"] <= GATE["wer_median"], f"{summary['wer_median']:.1%}"),
           (">= 85% of clips need <= 3 edits (gate)", summary["light_share"] >= GATE["light_share"], f"{summary['light_share']:.0%}")]
    out.append(("no draft row passes the 30-character subtitle limit", summary["too_long_rows"] == 0, f"{summary['too_long_rows']} rows"))
    if summary["row_median_ms"] is not None:
        out += [("row-start (nearest word) median <= 250 ms (gate)", summary["row_median_ms"] <= GATE["row_median_ms"], f"{summary['row_median_ms']:.0f} ms"),
                ("row-start (nearest word) p90 <= 500 ms (gate)", summary["row_p90_ms"] <= GATE["row_p90_ms"], f"{summary['row_p90_ms']:.0f} ms")]
    if baseline:
        d_wer = summary["wer_median"] - baseline["wer_median"]
        d_light = summary["light_share"] - baseline["light_share"]
        out += [("median WER not worse than P0.4 by > 2 points", d_wer <= TOLERANCE["wer_median"], f"{summary['wer_median']:.1%} vs {baseline['wer_median']:.1%}"),
                ("<=3-edit share not lower than P0.4 by > 5 points", d_light >= -TOLERANCE["light_share"], f"{summary['light_share']:.0%} vs {baseline['light_share']:.0%}")]
    return out


def render(provider, summary, baseline, results, failed):
    lines = [f"# Autosub regression check ({provider}, clips up to {CAP_SECONDS} s)", "",
             "| | clips | WER median | clips with <=3 edits | row-start median | row-start p90 |", "|---|---|---|---|---|---|"]

    def row(label, s):
        ms = lambda v: "-" if v is None else f"{v:.0f} ms"  # noqa: E731
        return f"| {label} | {s['clips']} | {s['wer_median']:.1%} | {s['light_share']:.0%} | {ms(s['row_median_ms'])} | {ms(s['row_p90_ms'])} |"

    lines.append(row("shipped service", summary))
    if baseline:
        lines.append(row("P0.4 run (cached adapters)", baseline))
    lines += ["", "| check | result | value |", "|---|---|---|"]
    lines += [f"| {label} | {'pass' if ok else '**FAIL**'} | {detail} |" for label, ok, detail in checks(summary, baseline)]
    if summary["draft_row_median_ms"] is not None:
        lines += ["", f"Draft row granularity (not gated): the distance from each labelled row start to the nearest draft row start is "
                      f"{summary['draft_row_median_ms']:.0f} ms median and {summary['draft_row_p90_ms']:.0f} ms p90. The hand-labelled rows are "
                      "shorter than the draft rows (up to 6 words and 30 characters), so a labelled start often falls inside a draft row."]
    low = sum(r["low_confidence_rows"] for r in results)
    lines += ["", f"Rows flagged low-confidence: {low} (gemini reports no confidence, so 0 is expected)."]
    if failed:
        lines += ["", "Clips without a draft (not scored): " + ", ".join(f"{n} ({why})" for n, why in failed)]
    worst = sorted(results, key=lambda r: -r["wer"])[:5]
    lines += ["", "Worst clips:"] + [f"- {r['name']}: WER {r['wer']:.0%}, {r['edits']} word edits" for r in worst]
    return "\n".join(lines) + "\n"


# --- run ----------------------------------------------------------------------------------------------

def run(base, provider, limit, names, pause, post=post_json, send_file=upload, wait=time.sleep, prepare=audio_only):
    eval_set = json.loads((HERE / "out" / "eval-set.json").read_text())
    truth = {c["name"]: c for c in json.loads((HERE / "timing-truth.json").read_text())["clips"]}
    clips = [c for c in eval_set["clips"] if c["duration"] <= CAP_SECONDS and (not names or c["name"] in names)]
    clips = clips[:limit] if limit else clips
    status, text = post(f"{base}/autosubProvider", {"autosubProvider": provider})
    if status != 200:
        raise SystemExit(f"cannot select provider {provider}: HTTP {status} {text[:200]}")
    folder = OUT / provider
    folder.mkdir(parents=True, exist_ok=True)
    results, failed = [], []
    for clip in clips:
        try:
            rows = draft_rows(base, clip, post, send_file, wait, prepare=prepare)
        except (DraftError, OSError, ValueError, subprocess.CalledProcessError) as e:
            failed.append((clip["name"], str(e)[:120]))
            print(clip["name"], "failed:", e, flush=True)
            continue
        (folder / f"{clip['name']}.json").write_text(json.dumps(rows, ensure_ascii=False))
        results.append(score_clip(clip, rows, truth.get(clip["name"], {}).get("rows"), cached_word_starts(clip["name"])))
        print(clip["name"], f"{len(rows)} rows, WER {results[-1]['wer']:.0%}", flush=True)
        wait(pause)
    summary = summarize(results)
    if summary is None:
        raise SystemExit("no clip produced a draft")
    baseline = summarize(baseline_scored(eval_set, truth, {r["name"] for r in results}, "gemini")) if provider == "gemini" else None
    text = render(provider, summary, baseline, results, failed)
    (OUT / f"{provider}-report.md").write_text(text)
    print(text)
    return 0 if all(ok for _, ok, _ in checks(summary, baseline)) else 1


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--url", default="http://localhost:8876")
    ap.add_argument("--provider", default="gemini", choices=("gemini", "local", "ytdlp"))
    ap.add_argument("--limit", type=int, help="only the first N clips")
    ap.add_argument("--clip", action="append", help="only this clip name (repeatable)")
    ap.add_argument("--pause", type=float, default=4.0, help="seconds between requests (free-tier rate limit)")
    args = ap.parse_args(argv)
    return run(args.url.rstrip("/"), args.provider, args.limit, set(args.clip or []), args.pause)


if __name__ == "__main__":
    raise SystemExit(main())
