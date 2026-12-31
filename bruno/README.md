# Minsi Bruno collection

Collection of HTTP requests to drive Minsi programmatically from [Bruno](https://www.usebruno.com/) (or the Bruno CLI), including a local file upload, clip computation, and the automatic draft subtitle call.

Open the `bruno/` directory as a collection in Bruno and select the **Local** environment. Edit its variables before running:

| Variable | Meaning |
|---|---|
| `baseUrl` | Minsi server URL, default `http://localhost:8876` |
| `source` | `LocalFile`, or a supported web video URL |
| `filename` | Output name `prefix_Name` (1–5 lowercase letters, `_`, capitalized name, not ending in `Gif`) |
| `uploadPath` | Absolute path to the local video file; its base name must equal `filename` |
| `artist`, `title` | MP3 ID3 tags |
| `cutStart`, `cutEnd` | Cut range in **milliseconds** |
| `loopbackSpeed`, `shiftVideoSync`, `reverseLoop` | Optional transform settings |
| `uploadLocalFile` | `true` on the first local-file compute (and for the draft, which uploads under the same name); `false` for web sources and incremental reruns |
| `autosubProvider` | `off`, `ytdlp`, `gemini` or `local` |
| `outputKind` | `video`, `gif`, `audio` or `transcript` |
| `subtitlesJson`, `draftRowsJson` | Filled automatically from the draft response; can also be edited by hand |

The collection's pre-request script builds the `State` JSON (`stateJson`) from these variables, so `Compute Clip` and `Generate Draft Subtitles` send the same clip request.

**Typical run**

1. `01 Setup / Check Dependencies`, `Get Config`, optionally `Select Autosub Provider`.
2. `02 Local File / Upload Local File` (skip for a web source).
3. `03 Compute / Compute Clip`, then `Status` until `Succeed`.
4. `04 Draft Subtitles / Generate Draft Subtitles` — sends `POST /autosub` with the same state and saves the returned rows into `subtitlesJson` (raw draft in `draftRowsJson`). The cut must be ≤ `autosubMaxSeconds` (25 s by default).
5. Review or edit `subtitlesJson` if needed, then `Compute Clip With Draft`, then `Status` until `Succeed`.
6. `03 Compute / Transcript` or `05 Utilities / Check Output` to inspect the results.

`POST /compute` starts an asynchronous job; `POST /autosub` is synchronous, creates no job and no output file, and leaves existing rows alone. `05 Utilities / Reset` clears all job state and output files on the server — use with care.
