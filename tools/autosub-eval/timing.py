"""Row-start times read off a burned-in *Gif.mp4 (issue #182).

Minsi burns subtitles as light, outlined text (colour and position vary per clip). The frame is
thresholded to a white-pixel mask per frame; a row starts when text appears or the
mask swaps for a clearly different one. Candidates are meant to be checked by eye
(see contact_sheet) before being stored as ground truth. Standard library + ffmpeg."""
import subprocess

W = 424  # band width in pixels; the height follows the band
WHITE, DARK = 150, 40
TABLE = bytes(1 if i >= 128 else 0 for i in range(256))

# Text = near-white pixels that touch the dark outline. Bright backgrounds (towels, lamps)
# have no outline, so they drop out.
def graph(band):
    """Filter graph for a vertical band (top, bottom) given as fractions of the frame height."""
    top, bottom = band
    h = int((bottom - top) * 240) // 2 * 2
    return (f"crop=iw:ih*{bottom - top}:0:ih*{top},scale={W}:{h},format=gray,split[a][b];"
         f"[a]lut=y='if(gte(val,{WHITE}),255,0)'[w];"
         f"[b]lut=y='if(lte(val,{DARK}),255,0)',dilation,dilation,dilation[d];"
         "[w][d]blend=all_mode=and")


DEFAULT_BAND = (0.68, 1.0)


def frames(path, band=DEFAULT_BAND, fps=30):
    """Yield (time, mask-as-int, mask pixel count) for a vertical band of each frame."""
    cmd = ["ffmpeg", "-v", "error", "-i", path, "-filter_complex", f"fps={fps},{graph(band)}",
           "-pix_fmt", "gray", "-f", "rawvideo", "-"]
    size = W * (int((band[1] - band[0]) * 240) // 2 * 2)
    with subprocess.Popen(cmd, stdout=subprocess.PIPE) as proc:
        i = 0
        while True:
            buf = proc.stdout.read(size)
            if len(buf) < size:
                break
            mask = buf.translate(TABLE)
            yield i / fps, int.from_bytes(mask, "big"), mask.count(1)
            i += 1


def row_starts(samples, min_pixels=40, swap_ratio=0.35, settle=2):
    """Times where text appears or is replaced. `samples` is an iterable of (t, mask, count).

    A frame is "text" when it has at least min_pixels mask pixels. A change is a swap when the
    XOR with the previous frame exceeds swap_ratio of the larger mask. A new row must then stay
    stable for `settle` frames, which ignores transition flicker. Run it on a thin band around the
    subtitle line (see `band`): on a whole frame, background clutter swamps the text."""
    samples = list(samples)
    starts = []
    if samples and samples[0][2] >= min_pixels:
        starts.append(0.0)
    for i in range(1, len(samples)):
        t, mask, count = samples[i]
        _, prev_mask, prev_count = samples[i - 1]
        if count < min_pixels:
            continue
        changed = prev_count < min_pixels or (mask ^ prev_mask).bit_count() > swap_ratio * max(count, prev_count)
        if not changed:
            continue
        tail = samples[i + 1:i + 1 + settle]
        if len(tail) == settle and all((m ^ mask).bit_count() <= swap_ratio * max(count, c) and c >= min_pixels for _, m, c in tail):
            starts.append(round(t, 3))
    return starts


def detect(path, band=DEFAULT_BAND, ratios=(0.35, 0.25, 0.15), merge=0.1):
    """Union of candidates from several swap sensitivities: no single setting finds every row,
    and false candidates are cheap to remove by eye."""
    samples = list(frames(path, band))
    found = sorted({t for r in ratios for t in row_starts(samples, swap_ratio=r)})
    merged = []
    for t in found:
        if not merged or t - merged[-1] >= merge:
            merged.append(t)
    return merged


def native_fps(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                          "stream=r_frame_rate", "-of", "csv=p=0", path], capture_output=True, text=True, check=True).stdout
    num, den = out.strip().split("/")
    return int(num) / int(den)


def contact_sheet(path, times, out_png, cols=4, width=424):
    """One png with the frame at each time, for checking candidates by eye."""
    fps = native_fps(path)
    frames_ = sorted({round(t * fps) for t in times})
    rows = -(-len(frames_) // cols)
    sel = "+".join(f"eq(n\\,{n})" for n in frames_) or "0"
    stamp = "drawtext=text='%{pts\\:hms}':x=8:y=8:fontsize=28:fontcolor=yellow:box=1:boxcolor=black@0.6"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-vf",
                    f"select='{sel}',scale={width}:-1,{stamp},tile={cols}x{rows}", "-frames:v", "1", out_png], check=True)
