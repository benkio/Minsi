"""Append reviewed rows for one clip: python3 review_store.py NAME 't[:lo]' ...
A bare time is a row whose start the detector located to one frame; 't:lo' is a row first seen at
t whose previous checked frame (without the row) was lo, so the true start is in (lo, t]."""
import json
import sys
from pathlib import Path

path = Path(__file__).resolve().parent / "out" / "reviewed.json"
data = json.loads(path.read_text()) if path.is_file() else {}
name, *rows = sys.argv[1:]
data[name] = [[float(r.split(":")[0]), float(r.split(":")[1]) if ":" in r else None] for r in rows]
path.write_text(json.dumps(data, indent=1))
print(name, len(rows), "rows")
