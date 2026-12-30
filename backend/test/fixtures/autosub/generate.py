"""Regenerates the autosub provider fixtures from the words recorded in the evaluation
(tools/autosub-eval/out/probe/abar_AmiciziaConHitler.gemini.json), written in each provider's wire
format. Run from the repository root:  python3 -I backend/test/fixtures/autosub/generate.py

- gemini-response.json: the Interactions response shape the eval parsed live (word_info annotations).
- whispercpp-words.json: whisper.cpp `-ojf -ml 1` shape. The word probabilities are illustrative (the
  eval did not keep them); two words are low on purpose so rows get flagged.
- ytdlp-captions.json3: YouTube automatic-caption (json3) shape for a clip that starts 12 s into the
  video, plus one event before and one after the clip."""
import json
from pathlib import Path

root = Path(__file__).resolve().parents[4]
out = Path(__file__).resolve().parent
words = json.loads((root / "tools/autosub-eval/out/probe/abar_AmiciziaConHitler.gemini.json").read_text())

gemini = {"steps": [{"type": "model_output", "content": [{
    "type": "text", "text": " ".join(w["text"] for w in words),
    "annotations": [{"type": "word_info", "text": w["text"], "start_offset": f'{w["start"]:.3f}s', "end_offset": f'{w["end"]:.3f}s'} for w in words]}]}]}
(out / "gemini-response.json").write_text(json.dumps(gemini, ensure_ascii=False, indent=1) + "\n")

probs = {"Hitler": 0.35, "anticomunista": 0.42}
whisper = {"transcription": [{
    "text": " " + w["text"], "offsets": {"from": round(w["start"] * 1000), "to": round(w["end"] * 1000)},
    "tokens": [{"text": "[_TT_0]", "p": 0.99}, {"text": " " + w["text"], "p": probs.get(w["text"], 0.9)}]} for w in words]}
(out / "whispercpp-words.json").write_text(json.dumps(whisper, ensure_ascii=False, indent=1) + "\n")

OFFSET = 12000
def event(ws):
    base = round(ws[0]["start"] * 1000)
    return {"tStartMs": OFFSET + base, "dDurationMs": round(ws[-1]["end"] * 1000) - base,
            "segs": [dict({"utf8": ("" if i == 0 else " ") + w["text"]}, **({} if i == 0 else {"tOffsetMs": round(w["start"] * 1000) - base})) for i, w in enumerate(ws)]}
json3 = {"events": [
    {"tStartMs": 3000, "dDurationMs": 900, "segs": [{"utf8": "prima"}]},
    event(words[:10]), event(words[10:]),
    {"tStartMs": 30000, "dDurationMs": 900, "segs": [{"utf8": "dopo"}]}]}
(out / "ytdlp-captions.json3").write_text(json.dumps(json3, ensure_ascii=False, indent=1) + "\n")
