# Minsi Backend

PureScript Express server for the Minsi web app. It serves the frontend (from `public/`), runs the API used by the UI, and executes video/audio/transcript pipelines (yt-dlp, ffmpeg, node-id3).

## Dependencies

- **PureScript** + **Spago** — build and package management
- **Node.js** — runtime (Express)
- **npm**: `express`, `node-id3` (and any transitive deps)

System tools used at runtime (must be on `PATH`): **ffmpeg** and **fc-list**. `yt-dlp` is downloaded by the `youtube-dl-exec` npm dependency and resolved through its bundled binary. MP3 tags are written by `node-id3`, so no `id3v2` binary is required.

Optional local service for punctuation/capitalization restoration (mainly for local non-Docker runs):
- see `../punctuation-service/README.md`
- backend reads `MINSI_PUNCTUATION_SERVICE_URL` (default: `http://127.0.0.1:8090/restore`)

## Setup

1. Install PureScript and Spago (if needed):
   ```bash
   npm install -g purescript spago
   ```

2. From the **backend** directory:
   ```bash
   npm install
   spago install
   ```

3. (Optional, recommended for transcript punctuation) start the local punctuation service:
   ```bash
   cd ../punctuation-service
   python -m venv .venv
   source .venv/bin/activate
   pip install -r requirements.txt
   uvicorn app:app --host 127.0.0.1 --port 8090
   ```

## Usage

### Development

1. **Build:**
   ```bash
   spago build
   ```

2. **Run the server:**
   ```bash
   spago run
   ```
   Listens on **http://localhost:8876**.

3. **Format:**
   ```bash
   npm run format:purs
   ```

### Behaviour

- Serves static files from **`../public/`** (relative to the backend directory).
- Root (`/`) serves **`index.html`**; other assets (e.g. `index.js`, `instructions.html`) are served by path.
- Exposes API routes used by the frontend (e.g. dependency check, compute, status).
- Writes output files (MP4, MP3, GIF, MD transcript) under **`public/output/`**.
- Loads known-artist MP3 cover images from **`public/covers/<prefix>.png`** (prefix without the trailing underscore, e.g. `pino.png`) and writes them as `node-id3` APIC front-cover frames; unknown artists and missing files produce no cover.

### Configuration

- **Port:** 8876 by default; override with the `MINSI_PORT` environment variable (see `Config.purs`).
- **Static root:** `../public/` (ensure the frontend is built and output is in `public/` before running).
