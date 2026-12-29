"""Corpus scan, stratified sampling, text normalisation and vocabulary for the
autosub evaluation (issue #181). Standard library only; reads the private corpus
and never writes into it."""
import json
import random
import re
import subprocess
import unicodedata
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from dataclasses import asdict, dataclass
from pathlib import Path

DURATION_BUCKETS = (("short", 0.0, 15.0), ("mid", 15.0, 60.0), ("long", 60.0, float("inf")))
STOPWORD_CAP = 0.5  # a word seen in more than this share of artists is not distinctive


@dataclass(frozen=True)
class Clip:
    artist: str
    prefix: str
    name: str
    mp3: str
    md: str
    duration: float
    bucket: str
    minsi: bool


def duration_bucket(seconds):
    for name, low, high in DURATION_BUCKETS:
        if low <= seconds < high:
            return name
    raise ValueError(f"negative duration {seconds}")


def normalise(text):
    """Lowercase, treat apostrophes and punctuation as spaces, collapse whitespace.
    Accents stay. "l'aria" and "l aria" compare equal, which is what Whisper and humans disagree on."""
    text = unicodedata.normalize("NFKC", text).lower()
    return re.sub(r"[\W_]+", " ", text).strip()


def tokens(text):
    return normalise(text).split()


def probe(mp3):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration:format_tags=encoder",
         "-of", "json", mp3], capture_output=True, text=True, check=True).stdout
    fmt = json.loads(out)["format"]
    return float(fmt["duration"]), str(fmt.get("tags", {}).get("encoder", ""))


def scan(roots, workers=8):
    """Every mp3 with a sibling .md, probed for duration and the Minsi encoder tag."""
    found = []
    for root in map(Path, roots):
        for mp3 in sorted(root.rglob("*.mp3")):
            md = mp3.with_suffix(".md")
            if not md.is_file():
                continue
            rel = mp3.relative_to(root).parts
            found.append((rel[0], mp3, md))

    def build(item):
        artist, mp3, md = item
        seconds, encoder = probe(str(mp3))
        stem = mp3.stem
        return Clip(artist, stem.split("_", 1)[0] if "_" in stem else "", stem, str(mp3), str(md),
                    seconds, duration_bucket(seconds), encoder.startswith("Minsi"))

    with ThreadPoolExecutor(workers) as pool:
        return list(pool.map(build, found))


def stratified_sample(clips, size, seed=1):
    """Round-robin over (artist, duration bucket) cells so every artist and bucket is represented."""
    cells = defaultdict(list)
    for c in clips:
        cells[(c.artist, c.bucket)].append(c)
    rng = random.Random(seed)
    for key in cells:
        cells[key].sort(key=lambda c: c.name)
        rng.shuffle(cells[key])
    order = sorted(cells)
    rng.shuffle(order)
    picked = []
    while len(picked) < size and any(cells.values()):
        for key in order:
            if cells[key] and len(picked) < size:
                picked.append(cells[key].pop())
    return sorted(picked, key=lambda c: (c.artist, c.name))


def read_text(clip):
    return Path(clip.md).read_text(encoding="utf-8").strip()


def distinctive_words(artist_texts, artist, limit=40, min_len=4):
    """Names (capitalised mid-sentence) and artist-specific frequent words, most frequent first."""
    own = Counter()
    names = Counter()
    for text in artist_texts[artist]:
        for sentence in re.split(r"(?<=[.!?])\s+|\n+", text):
            words = re.findall(r"[^\W_]+", sentence)
            for i, w in enumerate(words):
                if i and w[0].isupper() and len(w) >= min_len:
                    names[w] += 1
        own.update(t for t in tokens(" ".join(artist_texts[artist])) if len(t) >= min_len)
    share = Counter()
    for other, texts in artist_texts.items():
        share.update(set(t for t in tokens(" ".join(texts)) if len(t) >= min_len))
    spread = max(1, len(artist_texts))
    common = {w for w, n in share.items() if n / spread > STOPWORD_CAP}
    chosen = [w for w, _ in names.most_common(limit)]
    for w, _ in own.most_common():
        if len(chosen) >= limit:
            break
        if w not in common and w.capitalize() not in chosen and w not in chosen and own[w] > 1:
            chosen.append(w)
    return chosen[:limit]


def vocabulary_prompt(words, max_chars=600):
    prompt = ""
    for w in words:
        nxt = f"{prompt}, {w}" if prompt else w
        if len(nxt) > max_chars:
            break
        prompt = nxt
    return prompt


def build_vocabularies(clips, held_out, **kw):
    """Vocabulary per artist from clips NOT in the evaluation sample, so prompts never leak the answers."""
    held = {c.mp3 for c in held_out}
    texts = defaultdict(list)
    for c in clips:
        if c.mp3 not in held:
            texts[c.artist].append(read_text(c))
    return {a: vocabulary_prompt(distinctive_words(texts, a, **kw)) for a in sorted(texts)}


def write_eval_set(out_dir, clips, sample, vocabularies, seed):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    manifest = {
        "seed": seed,
        "corpus_clips": len(clips),
        "minsi_clips": sum(c.minsi for c in clips),
        "clips": [dict(asdict(c), reference=normalise(read_text(c))) for c in sample],
        "vocabularies": vocabularies,
    }
    path = out / "eval-set.json"
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    return path
