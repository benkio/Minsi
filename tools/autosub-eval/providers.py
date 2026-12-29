"""Provider adapters for the autosub evaluation (issue #183).

Every adapter returns the same thing, a list of timed `Word`s on the clip's own timeline, so the
evaluation (and later the feature) can swap providers without caring where words come from.

  python3 -I providers.py openrouter clip.mp3 [--model X:free] [--prompt "names..."]
  python3 -I providers.py gemini clip.mp3
  python3 -I providers.py local clip.mp3 --whisper-model ggml-large-v3.bin
  python3 -I providers.py ytdlp NAME --sources sources.json

- openrouter: free OpenRouter speech-to-text only (`fish-audio/transcribe-2-pro:free`); paid models are refused.
- gemini:     Gemini Transcribe (key in GEMINI_API_KEY), free tier available.
- local:      whisper.cpp (`whisper-cli`), one word per segment. No torch.
- ytdlp:      YouTube captions for clips with a known source (`sources.json`, see `ytdlp`).

Standard library + ffmpeg/yt-dlp/whisper-cli on PATH. Network and subprocess calls are injectable
so tests run offline."""
import base64
import json
import os
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from pathlib import Path

OPENROUTER_URL = "https://openrouter.ai/api/v1/audio/transcriptions"
FREE_MODEL = "fish-audio/transcribe-2-pro:free"  # the only free OpenRouter STT model; paid models are refused


@dataclass(frozen=True)
class Word:
    text: str
    start: float  # seconds
    end: float


class Unavailable(Exception):
    """The provider cannot handle this clip (no key, no source, tool missing). Not a bug in the clip."""


def words_text(words):
    return " ".join(w.text for w in words)


# --- openrouter ------------------------------------------------------------------------------

def _post(url, body, headers, timeout=120):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST",
                                 headers={"Content-Type": "application/json", **headers})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read())
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{urllib.parse.urlparse(url).hostname} HTTP {e.code}: {e.read()[:300].decode(errors='replace')}") from None


def parse_openrouter(response):
    """`verbose_json` response -> words. Raises if the provider returned no word timestamps."""
    words = response.get("words")
    if not words:
        raise RuntimeError("openrouter returned no word timestamps (provider ignores verbose_json?)")
    return [Word(w["word"].strip(), float(w["start"]), float(w["end"])) for w in words if w["word"].strip()]


def openrouter(mp3, language="it", prompt=None, model=FREE_MODEL, api_key=None, post=_post):
    """OpenRouter speech-to-text, free models only: a model id without the `:free` suffix is
    refused, so this adapter can never cost money. `prompt` support depends on the provider."""
    if not model.endswith(":free"):
        raise Unavailable(f"{model} is not a free model; paid models are disabled (no cost allowed)")
    key = api_key or os.environ.get("OPENROUTER_API_KEY")
    if not key:
        raise Unavailable("OPENROUTER_API_KEY is not set")
    body = {"model": model, "language": language, "response_format": "verbose_json",
            "timestamp_granularities": ["word"],
            "input_audio": {"data": base64.b64encode(Path(mp3).read_bytes()).decode(), "format": "mp3"}}
    if prompt:
        body["prompt"] = prompt
    return parse_openrouter(post(OPENROUTER_URL, body, {"Authorization": f"Bearer {key}"}))


# --- gemini ----------------------------------------------------------------------------------

GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/interactions"
GEMINI_MODEL = "gemini-transcribe-1"


def parse_gemini(response):
    """Interactions response -> words from the `word_info` annotations ("0.100s" offsets)."""
    out = []
    for step in response.get("steps", []):
        for content in step.get("content", []):
            for a in content.get("annotations", []):
                if a.get("type") == "word_info" and a.get("text", "").strip():
                    out.append(Word(a["text"].strip(), float(a["start_offset"].rstrip("s")), float(a["end_offset"].rstrip("s"))))
    if not out:
        raise RuntimeError("gemini returned no word_info annotations")
    return out


def gemini(mp3, language="it", model=GEMINI_MODEL, api_key=None, post=_post):
    """Gemini Transcribe via the Interactions API, verbatim mode with word timestamps. Custom
    vocabulary cannot be combined with word timestamps, so there is no `prompt`. Free tier exists
    (content may be used by Google to improve its products). The inline-audio key names
    (`data`, `mime_type`) are not in the public page and are unverified until the first live call."""
    key = api_key or os.environ.get("GEMINI_API_KEY")
    if not key:
        raise Unavailable("GEMINI_API_KEY is not set")
    body = {"model": model,
            "input": [{"type": "audio", "data": base64.b64encode(Path(mp3).read_bytes()).decode(), "mime_type": "audio/mp3"}],
            "generation_config": {"transcription_config": {
                "language_codes": [language], "mode": {"type": "verbatim", "timestamp_granularities": ["word"]}}}}
    return parse_gemini(post(GEMINI_URL, body, {"x-goog-api-key": key}))


# --- local (whisper.cpp) ---------------------------------------------------------------------

def parse_whispercpp(doc):
    """whisper.cpp `-oj -ml 1` output: one word per `transcription` entry, offsets in ms."""
    out = []
    for seg in doc["transcription"]:
        text = seg["text"].strip()
        if text:
            out.append(Word(text, seg["offsets"]["from"] / 1000, seg["offsets"]["to"] / 1000))
    return out


def local(mp3, language="it", prompt=None, whisper_model=None, binary="whisper-cli", run=subprocess.run):
    """whisper.cpp with word-level segments. `whisper_model` is a ggml model file."""
    model = whisper_model or os.environ.get("WHISPER_MODEL")
    if not model:
        raise Unavailable("WHISPER_MODEL (a ggml model file) is not set")
    with tempfile.TemporaryDirectory() as d:
        wav = Path(d) / "a.wav"
        run(["ffmpeg", "-v", "error", "-i", str(mp3), "-ar", "16000", "-ac", "1", str(wav)], check=True)
        cmd = [binary, "-m", model, "-f", str(wav), "-l", language, "-oj", "-ml", "1", "-sow",
               "-of", str(Path(d) / "out")]
        if prompt:
            cmd += ["--prompt", prompt]
        try:
            run(cmd, check=True, capture_output=True)
        except FileNotFoundError:
            raise Unavailable(f"{binary} not found on PATH") from None
        return parse_whispercpp(json.loads((Path(d) / "out.json").read_text()))


# --- ytdlp -----------------------------------------------------------------------------------

def parse_json3(doc, offset=0.0, duration=None):
    """YouTube json3 captions -> words on the clip's timeline. Auto captions carry per-word
    offsets (`tOffsetMs`); manual captions do not, so those words share their event's span.
    `offset` is where the clip starts inside the source video; words outside the clip are dropped."""
    out = []
    for ev in doc.get("events", []):
        segs = ev.get("segs")
        if not segs:
            continue
        base = ev["tStartMs"] / 1000
        span = ev.get("dDurationMs", 0) / 1000
        for i, seg in enumerate(segs):
            text = seg.get("utf8", "").strip()
            if not text:
                continue
            start = base + seg.get("tOffsetMs", 0) / 1000
            nxt = base + segs[i + 1]["tOffsetMs"] / 1000 if i + 1 < len(segs) and "tOffsetMs" in segs[i + 1] else base + span
            out.append(Word(text, round(start - offset, 3), round(max(nxt, start) - offset, 3)))
    return [w for w in out if w.end > 0 and (duration is None or w.start < duration)]


def ytdlp(source, language="it", run=subprocess.run):
    """Captions for a clip cut from a known video. `source` is {"url": ..., "start": seconds into
    the video, "duration": clip seconds}. Prefers manual captions, falls back to automatic."""
    if not source or not source.get("url"):
        raise Unavailable("no known source URL for this clip")
    with tempfile.TemporaryDirectory() as d:
        try:
            run(["yt-dlp", "--skip-download", "--write-subs", "--write-auto-subs", "--sub-langs", language,
                 "--sub-format", "json3", "-o", str(Path(d) / "s"), source["url"]], check=True, capture_output=True)
        except FileNotFoundError:
            raise Unavailable("yt-dlp not found on PATH") from None
        files = sorted(Path(d).glob("s.*.json3"))
        if not files:
            raise Unavailable("the video has no captions in this language")
        return parse_json3(json.loads(files[0].read_text()), source.get("start", 0.0), source.get("duration"))


# --- registry / cli ----------------------------------------------------------------------------

PROVIDERS = ("openrouter", "gemini", "local", "ytdlp")


def main(argv=None):
    import argparse
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("provider", choices=PROVIDERS)
    ap.add_argument("target", help="mp3 path (openrouter, local) or clip name (ytdlp)")
    ap.add_argument("--language", default="it")
    ap.add_argument("--prompt")
    ap.add_argument("--model", default=FREE_MODEL, help="openrouter: must be a :free model")
    ap.add_argument("--whisper-model")
    ap.add_argument("--sources", default="sources.json", help="ytdlp: {clip name: {url, start, duration}}")
    args = ap.parse_args(argv)
    try:
        if args.provider == "openrouter":
            words = openrouter(args.target, args.language, args.prompt, args.model)
        elif args.provider == "gemini":
            words = gemini(args.target, args.language)
        elif args.provider == "local":
            words = local(args.target, args.language, args.prompt, args.whisper_model)
        else:
            words = ytdlp(json.loads(Path(args.sources).read_text()).get(args.target), args.language)
    except Unavailable as e:
        print(f"unavailable: {e}", file=sys.stderr)
        return 2
    print(json.dumps([w.__dict__ for w in words], ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
