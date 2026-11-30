# Minsi Frontend

PureScript frontend for the Minsi video clip extractor. It provides the web UI (Bootstrap, YouTube embed), previews MP4/GIF/MP3 outputs, and lets users download all generated files including transcript `.md`.

## Dependencies

- **PureScript** + **Spago** — build and package management

The backend must be running (see [root README](../README.md)) so the app can call its API and load/serve assets.

## Setup

1. Install PureScript and Spago (if needed):
   ```bash
   npm install -g purescript spago
   ```

2. From the **frontend** directory:
   ```bash
   spago install
   ```

## Usage

### Development

1. **Build:**
   ```bash
   spago build
   ```

2. **Bundle for the browser:**
   ```bash
   spago bundle -p minsi-frontend --platform browser --source-maps --minify --outfile=../public/index.js
   ```
   This writes the app bundle to **`public/index.js`**, which the backend serves.

3. **Tests:**
   ```bash
   spago test
   ```

4. **Format:**
   ```bash
   npm run format:purs
   ```

### Production

After bundling, open **http://localhost:8080** (with the backend running). The backend serves `index.html`, `index.js`, and other files from `public/`.

## Source layout

| Folder | Contents |
|---|---|
| `src/Dom/` | Thin, app-agnostic wrappers around browser/DOM elements |
| `src/Components/` | The app's HTML structure: element ids/classes, typed component records, lenses, modals |
| `src/Endpoints/` | HTTP calls to the backend |
| `src/Handlers/Buttons/` | Click handlers for buttons |
| `src/Handlers/Inputs/` | Handlers for text/number/range inputs |
| `src/Handlers/Global/` | Window-level handlers (keyboard, close confirmation, errors) |
| `src/Handlers/{InputVideo,ResultMedia,Subtitles}/` | Handlers grouped by UI area |
| `src/model/state/` | Conversion between the DOM and the shared `State` |
| `src/Startup/` | One-off checks run when the page loads |
