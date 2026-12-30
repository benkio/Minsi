# Minsi

**Opinionated Video Clip, GIF, Audio & Transcript Extractor**

A web application to download supported video URLs (YouTube and selected mirror hosts) and produce customized clips: **video** (MP4), **MP3** audio, **GIF** (with optional subtitles), and a **transcript** (`.md`), with best-possible quality.

**PROJECT IN MAINTENANCE MODE**
I don't plan to develop new features on this for now. Just fix bugs and keep it working

## Project structure

- **[Frontend](./frontend/README.md)** — PureScript UI (Bootstrap, YouTube embed)
- **[Backend](./backend/README.md)** — PureScript Express server (yt-dlp, ffmpeg, node-id3)
- **[Shared](./shared/)** — Contains shared types and logic between Frontend and Backend

## Specs

The intended behaviour of Minsi is written down as Allium specs in [`specs/`](./specs/). They are the source of truth: when code and spec disagree, one of them is a bug.

- [`specs/minsi.allium`](./specs/minsi.allium): the backend (processing service) domain: clip requests and validation, jobs, the incremental pipeline, uploads, output files and retention, automatic draft subtitles, transcripts, reset.
- [`specs/minsi-ui.allium`](./specs/minsi-ui.allium): the web UI: form and validation, the Apply flow, subtitle table, automatic draft subtitles, export/import, downloads, reset, outcome reporting. It imports the backend spec as `core`.

### Reading them

- `entity` and `value` declarations describe the data; `rule` blocks describe behaviour as `when` (trigger), `requires` (preconditions) and `ensures` (outcome).
- `surface` blocks describe what each party can see and do; `guarantee` entries are properties that must always hold.
- `@guidance` comments are non-normative advice, not requirements.
- A `-- known divergence:` comment marks a place where the code deliberately differs from the spec. There are currently none (`grep -rn "known divergence" specs`).

### Validating them

Both specs must be passed together (the UI spec depends on the backend one):

```bash
allium check specs/minsi.allium specs/minsi-ui.allium
allium analyse specs/minsi.allium specs/minsi-ui.allium
```

`allium` is the Allium CLI. The `allium` Claude Code plugin skills (`allium:weed` for drift checks, `allium:tend` for spec edits, `allium:propagate` for tests, `allium:witness` for attestation) are optional tooling. The CI workflow does not run the Allium CLI.

### Updating them

1. Change the spec first, then the code.
2. Keep `allium check` and `allium analyse` clean.
3. `allium plan specs/minsi.allium` (one file per call; also works for the UI spec) lists the test obligations. Tests that name an obligation id must keep that id, and a generated test must never be weakened to make it pass.

### Tests derived from the specs

Tests live in `backend/test`, `shared/test` and `frontend/test`. A test description starts with the obligation id it covers, for example `rule-failure.ClipPipelineFails.1`. Obligations without a test (136 at the time of writing) are recorded with a reason in [`specs/witness/minsi-alignment.ledger.json`](./specs/witness/minsi-alignment.ledger.json). The independent attestation of the alignment is in [`specs/witness/minsi-alignment.witness.json`](./specs/witness/minsi-alignment.witness.json). [`specs/ALIGNMENT-MILESTONE.md`](./specs/ALIGNMENT-MILESTONE.md) tracks the alignment work.

Run the builds and tests of all three projects with:

```bash
./ValidateAll.sh
```

If `spago test` runs tests that are not in the source, stale compiled modules from another branch are the likely cause: run `rm -rf */output` and retry.

## System dependencies

Required for video/audio processing. `ffmpeg` and `fc-list` must be on your `PATH`. The backend/container gets `yt-dlp` from the `youtube-dl-exec` npm dependency; the `start-minsi.sh` cookie-export helper still needs `yt-dlp` on the host `PATH`.

| Tool     | Purpose                    |
|----------|----------------------------|
| **ffmpeg** | Video/audio conversion (host `PATH`) |
| **yt-dlp** | Video download from supported hosts (bundled for backend/container; host `PATH` needed only for cookie export) |
| **fc-list** | Font listing (subtitles, host `PATH`) |

MP3 tags (artist/title/encoder) are written by the npm dependency `node-id3`; no separate `id3v2` binary is needed.

You also need **Impact** and **Arial Black** fonts installed if you use subtitles.

## Quick start

1. **Backend** (from project root):
   ```bash
   cd backend
   npm install
   spago build
   spago run
   ```
   Server runs at **http://localhost:8876**.

   Optional local punctuation restoration for transcript generation:
   ```bash
   cd punctuation-service
   python -m venv .venv
   source .venv/bin/activate
   pip install -r requirements.txt
   uvicorn app:app --host 127.0.0.1 --port 8090
   ```
   (See `punctuation-service/README.md` for offline/cache mode and troubleshooting.)

2. **Frontend** (in another terminal):
   ```bash
   cd frontend
   spago install
   spago build
   spago bundle -p minsi-frontend --platform browser --source-maps --minify --outfile=../public/index.js
   ```

3. **Use the app**
   - Open **http://localhost:8876** in your browser.
  - See **[Instructions](http://localhost:8876/instructions.html)** for how to get video, MP3, GIF, and transcript outputs from a supported video URL.

Output files are written to **`public/output/`** (e.g. `rphjb_Hello.mp4`, `rphjb_Hello.mp3`, `rphjb_HelloGif.mp4`, `rphjb_Hello.md`).
The output filename must follow the format `prefix_Name`: 1–5 lowercase letters, an underscore, then a capitalized name with letters and numbers. The name must not end in `Gif`.

### Known-artist MP3 covers

The folder **`public/covers/`** holds the cover images for known artists. Each image is named after the artist's output prefix, without the trailing underscore: the `pino_` prefix uses `public/covers/pino.png`, `rphjb_` uses `public/covers/rphjb.png`, and so on. The folder is loaded at runtime; the artist-to-prefix map lives in [`shared/src/Model/ArtistPrefix.purs`](./shared/src/Model/ArtistPrefix.purs).

When generating an MP3, Minsi looks up the artist entered in the UI, resolves the matching image and embeds it as an ID3 front-cover picture through `node-id3`'s `image`/APIC frame. If the artist is unknown, or the expected image file is missing, no cover is embedded. To add a cover: add the artist and prefix to the shared map, then place a small PNG at `public/covers/<prefix>.png`.

## Running with Docker

The project includes a multi-stage **Dockerfile** that builds the frontend and backend and runs the app with only the required runtime dependencies (Node, ffmpeg, yt-dlp, fonts). `yt-dlp` is downloaded by `youtube-dl-exec` during `npm ci` and shipped in the backend `node_modules`; the backend resolves that binary through the wrapper.

The Docker image is published on Docker Hub: [benkio/minsi](https://hub.docker.com/r/benkio/minsi).

### From scratch (new machine with Docker installed)

#### 1. Pull the image

```bash
docker pull benkio/minsi:latest
```

#### 2a. Single Script - Port 8876 - With Cookies:

Recommended one-command startup (no clone required):

```bash
curl -fsSL https://raw.githubusercontent.com/benkio/minsi/main/start-minsi.sh -o start-minsi.sh
chmod +x ./start-minsi.sh
./start-minsi.sh
```

`start-minsi.sh` tries to export browser cookies from host profiles and then starts `docker run -d`. By default it tries `chrome`, `chromium`, `brave`, `firefox`, `edge`, `opera`, `vivaldi`, `safari`, writes `~/.config/minsi/cookies.txt`, and mounts that file to the container as read-only when available.

If you cloned the project, you can run the local script directly from repo root:

```bash
./start-minsi.sh
```

Useful options:

```bash
./start-minsi.sh --browser firefox --browser chrome --output "$HOME/.config/minsi/cookies.txt"
./start-minsi.sh --strict-cookies
./start-minsi.sh --no-pull
./start-minsi.sh --image benkio/minsi:latest --container minsi-app --port 8876
./start-minsi.sh -e MINSI_GEMINI_API_KEY=your_key -e MINSI_AUTOSUB_PROVIDER=gemini
```

Pass environment variables to `docker run` with repeatable `-e` / `--env` flags, just like `docker run -e VAR=VALUE` (or `-e VAR` to pass through the value from your current shell). User-supplied variables are applied after script defaults, so you can override values like `YTDLP_COOKIES_FILE`.

Notes:
- `cookies.txt` must be in Netscape format (the format yt-dlp expects).
- Keep the mount read-only (`:ro`) and avoid committing cookie files anywhere in this repository.
- Minsi now tries `YTDLP_COOKIES_FILE` first, then no cookies, then browser-cookie extraction fallbacks.
- The startup helper script is at [`./start-minsi.sh`](./start-minsi.sh).

#### 2b. Manual - Port 8876 - No Cookies:

```bash
docker run -d --name minsi-app -p 8876:8876 benkio/minsi:latest
```

#### 3. Open the App

Then open **http://localhost:8876** in your browser.

The Docker image now includes the local punctuation restoration service used for transcript post-processing, so no extra sidecar container is required.

The image is built for **linux/amd64**. On **ARM** (e.g. Apple Silicon) it runs via emulation. To avoid the platform warning, run with:
`docker run --platform linux/amd64 -d --name minsi-app -p 8876:8876 benkio/minsi:latest`.

Useful commands:

- **See logs:** `docker logs -f minsi-app`
- **Stop:** `docker stop minsi-app`
- **Remove:** `docker rm minsi-app`
- **Run on a different port:** `docker run -d --name minsi-app -p 3000:8876 benkio/minsi:latest` → open `http://localhost:3000`
- **Change the in-container port:** set `MINSI_PORT` (default `8876`), e.g. `docker run -d --name minsi-app -e MINSI_PORT=9000 -p 9000:9000 benkio/minsi:latest`

Optional env overrides (container):
- `MINSI_PUNCTUATION_SERVICE_URL` (default `http://127.0.0.1:8090/restore`)
- `MINSI_PUNCTUATION_HOST` (default `127.0.0.1`)
- `MINSI_PUNCTUATION_PORT` (default `8090`)
- `MINSI_PUNCTUATION_LOCAL_FILES_ONLY=true` to force offline-cache-only model loading
- `MINSI_AUTOSUB_PROVIDER` = `off` (default) | `gemini` | `ytdlp` | `local`
- `MINSI_GEMINI_API_KEY` — required when `MINSI_AUTOSUB_PROVIDER=gemini`
- `MINSI_AUTOSUB_MAX_SECONDS` (default `25`) — longest clip a draft is generated for
- `MINSI_WHISPER_MODEL` — path to a ggml whisper.cpp model file, required when `MINSI_AUTOSUB_PROVIDER=local`
- `MINSI_WHISPER_BIN` (default `whisper-cli`) — whisper.cpp executable used by the `local` provider

#### Automatic subtitle drafts (opt-in)

Automatic draft subtitles are **off by default**. Set `MINSI_AUTOSUB_PROVIDER` to enable and select a free provider:

- `off` (default): the UI shows no auto-subtitle control and `POST /autosub` answers `disabled`.
- `gemini` (recommended default when enabling): remote transcription on the free Gemini tier; needs `MINSI_GEMINI_API_KEY` (free-tier key without billing). No image change.
- `ytdlp`: uses existing captions from the video through the bundled `yt-dlp`; no API key or model, only available for web-URL videos with captions.
- `local`: whisper.cpp on the machine running Minsi. It needs a `whisper-cli` executable (`MINSI_WHISPER_BIN`) and a ggml model file (`MINSI_WHISPER_MODEL`, e.g. `large-v3-turbo`, ~1.6 GB). Neither is in the published Docker image, so `local` is meant for a native run, or for a custom image you build yourself with both added. Rows carry per-word confidence, which the UI uses to highlight doubtful rows.

Draft rows hold at most 6 words and **30 characters** (the subtitle row limit), split on punctuation and pauses of more than 300 ms; a single word longer than 30 characters stays alone. The Gemini free tier may use submitted content to improve Google's products, so do not send private audio through it.

**Docker image size.** The autosub feature adds no dependency to the image: `gemini` is an HTTPS call from the backend, `ytdlp` reuses the `yt-dlp` already bundled, and no whisper binary or model is baked in, so the image grows only by the compiled backend code: measured 2.388 GB before the feature vs 2.393 GB with it (+4.6 MB, about 0.2%). Keeping `local` out of the image avoids a ~1.6 GB model plus the whisper.cpp build.

`MINSI_AUTOSUB_MAX_SECONDS` (default `25`) limits which clips can get a draft; longer clips are refused. Unknown or unset provider values leave the feature off. The browser reads the non-secret settings (`autosubEnabled`, `autosubMaxSeconds`) from `GET /config`.

`POST /autosub` takes the same JSON as `POST /compute` and returns `{ "rows": [ { "subtitle": <Subtitle>, "confidence": <number, omitted when the provider reports none> } ] }`: review-only draft rows in the default style, with no job and no output file (the clip's audio is a scratch file removed afterwards). Errors: `400` when off, invalid, or the clip is over the cap; `422` when the provider cannot handle the clip (no key, model, source URL or captions); `502` when the provider fails or times out.

In the UI, **Generate draft subtitles** (under Apply) appears only while a provider is enabled. It is disabled, with the reason shown, without a source, with an invalid cut, or for a cut over the cap. It never replaces existing rows without confirmation, fills the table latest start first, highlights rows whose confidence is below 0.5 (gemini and ytdlp report none, so their rows are never flagged), and leaves the table unchanged when the draft fails.

### Updating the image

When a newer `benkio/minsi:latest` is published, the app will show a blocking dialog at the top linking here.
The banner is dialog by a simple backend check comparing `backend/src/Config.purs` `currentVersion` with the latest GitHub tag from `https://api.github.com/repos/benkio/minsi/tags`.

Pull the new image:

```bash
docker pull benkio/minsi:latest
```

Recreate the container so it uses the new image:

```bash
docker stop minsi-app
docker rm minsi-app
docker run -d --name minsi-app -p 8876:8876 benkio/minsi:latest
```

### Build the image locally (optional)

From the project root:

```bash
docker build --platform linux/amd64,linux/arm64  -t benkio/minsi:latest .
```

## Using Minsi from your phone

Minsi runs on your PC; the phone only needs a browser. The server listens on all network interfaces (port **8876**), so any device that can reach the PC on that port can use it. This is for your local network or a private tailnet only: **do not expose the port to the public internet** (Minsi has no authentication).

### 1. Allow port 8876 through the PC firewall

Only needed if the PC's firewall blocks incoming connections. Allow **TCP 8876** from your local network only.

- **Windows** (PowerShell as Administrator):
  `New-NetFirewallRule -DisplayName "Minsi" -Direction Inbound -Protocol TCP -LocalPort 8876 -Action Allow -Profile Private`
- **Linux (ufw)**: `sudo ufw allow from 192.168.0.0/16 to any port 8876 proto tcp` (adjust the subnet to yours)
- **macOS**: System Settings → Network → Firewall. Allow incoming connections for Docker (or Node, if you run it without Docker).

Docker Desktop publishes the port on all interfaces by default (`-p 8876:8876`). Do not change it to `-p 127.0.0.1:8876:8876`, which would make it reachable only from the PC itself.

### 2. Same Wi-Fi

1. Connect the phone to the same Wi-Fi network as the PC.
2. Find the PC's LAN IP: `ipconfig` (Windows), `ip addr` (Linux) or `ipconfig getifaddr en0` (macOS).
3. On the phone open `http://<pc-lan-ip>:8876`, e.g. `http://192.168.1.20:8876`.

If it does not load, check the firewall rule above and that the router does not isolate Wi-Fi clients ("AP/client isolation" on guest networks).

### 3. From anywhere with Tailscale

[Tailscale](https://tailscale.com/) (free personal plan, open-source clients, built on WireGuard) creates a private network between your devices, so the phone can reach the PC from mobile data or any other Wi-Fi without opening ports on your router.

1. Install Tailscale on the PC and on the phone ([downloads](https://tailscale.com/download)).
2. Log in with the **same account** on both devices.
3. Find the PC's tailnet address: the MagicDNS name (e.g. `my-pc.tailnet-name.ts.net`) or the `100.x.y.z` IP shown in the Tailscale app, or run `tailscale ip -4` on the PC.
4. On the phone (with Tailscale connected) open `http://<magicdns-name-or-100.x.y.z>:8876`.

The Tailscale interface may be treated as a separate network by the PC firewall; allow TCP 8876 there as well (on Windows, a rule with `-Profile Any` or `Public`, restricted to the Tailscale range `100.64.0.0/10`).

### Install on the home screen and share links into Minsi

Minsi ships a web app manifest and icons, so the phone browser can add it to the home screen (Android Chrome: menu → *Install app* / *Add to Home screen*; iOS Safari: Share → *Add to Home Screen*). There is no offline mode: the app still needs the server.

The manifest also declares a **Web Share Target**. Once Minsi is installed as an app, *Share* on a YouTube video lists Minsi, and opening it fills the URL field with the shared link. This has two limits:

- Browsers only offer share targets and install the app (rather than a plain shortcut) in a **secure context**: HTTPS, or `localhost`. Over `http://<pc-lan-ip>:8876` the home-screen shortcut works but Minsi will not appear in the share sheet.
- iOS Safari does not support share targets at all.

## Publish Docker Image

A GitHub Actions workflow (**Publish Docker Image**) can build and push the image to Docker Hub.
Trigger it manually from the Actions tab, specifying a tag (defaults to `latest`).
It requires `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` repository secrets.

To publish manually instead:

```bash
docker build --platform linux/amd64,linux/arm64  -t benkio/minsi:latest .
docker push benkio/minsi:latest
```

## CI & Automation

| Workflow | Trigger | Purpose |
|----------|---------|---------|
| **CI** (`ci.yml`) | Every push | Builds, formats, and tests both backend and frontend. Also builds and smoke-tests the Docker image. |
| **Publish Docker Image** (`publish.yml`) | Manual (`workflow_dispatch`) | Builds and pushes the Docker image to Docker Hub. |
| **Update Dependencies** (`update-dependencies.yml`) | Weekly (Monday 09:00 UTC) or manual | Updates npm and spago dependencies, opens a PR, and auto-merges if CI passes. |

## Bundle for Node

From the project root you can run **`./bundle.sh`** to build the frontend, copy assets, build and bundle the backend, and patch the server for the dist layout. Then run `node dist/server.js` (from project root or from `dist/`).

Manual steps (if you prefer):

0. Be sure to be able to run the project from the `backend` and everything works.
1. Copy `public` and `node_modules` into the dist folder:
   ```bash
   cp -r public/ dist/public/
   cp -r backend/node_modules/ dist/node_modules/
   ```
2. In `backend/src/Constants.purs`, change `publicDir` from `"../public"` to `"./public"`.
3. From the backend directory, run `spago build`.
4. Bundle the backend into a single JS file (using `backend/run.js` so the server actually starts—the compiled PureScript only exports `main`, it doesn’t call it):
   ```bash
   npx esbuild backend/run.js --bundle --platform=node --outfile=dist/server.js --packages=external
   ```
5. Test with `node dist/server.js` (from project root or from `dist/`).

## Motivation

I needed a single tool to turn a video clip into:

- A **GIF** (with optional subtitles)
- An **MP3** audio extract
- A **video** clip
- A **transcript** (`.md`)

[This script](https://gist.github.com/benkio/103960b7b5a5781c222df1c4e31544a2) did the job; Minsi adds a **web UI** so it’s easier to use.
