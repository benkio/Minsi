# Stage 1: build frontend and backend
FROM node:24-bookworm-slim AS builder

WORKDIR /usr/src/minsi

# Install only build deps (no ffmpeg/yt-dlp needed for build).
# python3 >= 3.11 is required by the youtube-dl-exec preinstall check.
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    git \
    python3 \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g spago@next purescript esbuild

# Copy package files first for better layer caching
COPY backend/package.json backend/package-lock.json* backend/
COPY frontend/spago.yaml frontend/spago.lock* frontend/

# Copy full source
COPY . .

# Bundle frontend
WORKDIR /usr/src/minsi/frontend
RUN spago build && \
    spago bundle -p minsi-frontend --platform browser --source-maps --minify --outfile=../public/index.js

# Build backend. Skip youtube-dl-exec's postinstall download (GitHub API rate
# limits make it unreliable); the runtime image installs yt-dlp directly.
WORKDIR /usr/src/minsi/backend
RUN YOUTUBE_DL_SKIP_DOWNLOAD=1 npm ci && spago build

# Stage 2: minimal runtime image
FROM node:24-bookworm-slim

WORKDIR /usr/src/minsi

# Runtime system deps; use latest shared FFmpeg build.
# Shared FFmpeg avoids DNS issues seen with fully static binaries in containers.
# yt-dlp is installed as a standalone binary below and used by the
# youtube-dl-exec wrapper via YOUTUBE_DL_DIR.
RUN echo "deb http://deb.debian.org/debian/ bookworm main contrib" > /etc/apt/sources.list.d/bookworm.list && \
    echo "deb http://security.debian.org/ bookworm-security main contrib" >> /etc/apt/sources.list.d/bookworm.list && \
    apt-get update && apt-get install -y --no-install-recommends \
    libc6 \
    python3 \
    python3-pip \
    python3-venv \
    ttf-mscorefonts-installer \
    fontconfig \
    curl \
    xz-utils \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

ARG TARGETARCH

# Latest shared FFmpeg release (FFmpeg-Builds). Asset names change with every
# autobuild, so resolve the current one from the GitHub releases API.
RUN case "${TARGETARCH}" in \
      amd64) FFMPEG_ARCH="linux64" ;; \
      arm64) FFMPEG_ARCH="linuxarm64" ;; \
      *) echo "Unsupported architecture: ${TARGETARCH}" && exit 1 ;; \
    esac \
    && FFMPEG_URL="$(curl -fsSL -H 'User-Agent: minsi-docker-build' \
        https://api.github.com/repos/FFmpeg-Builds/FFmpeg-Builds/releases/latest \
        | python3 -c 'import json, re, sys; assets = json.load(sys.stdin)["assets"]; matches = [a["browser_download_url"] for a in assets if re.search(r"-" + sys.argv[1] + r"-gpl-shared\.tar\.xz$", a["name"])]; print(matches[0])' \
        "${FFMPEG_ARCH}")" \
    && curl -fsSL "${FFMPEG_URL}" \
      -o /tmp/ffmpeg.tar.xz \
    && mkdir -p /opt/ffmpeg \
    && tar -xJf /tmp/ffmpeg.tar.xz -C /opt/ffmpeg --strip-components=1 \
    && ln -sf /opt/ffmpeg/bin/ffmpeg /usr/local/bin/ffmpeg \
    && ln -sf /opt/ffmpeg/bin/ffprobe /usr/local/bin/ffprobe \
    && rm -f /tmp/ffmpeg.tar.xz

# Latest yt-dlp release (direct asset URL, no GitHub API rate limit)
RUN case "${TARGETARCH}" in \
      amd64) YTDLP_ARCH="" ;; \
      arm64) YTDLP_ARCH="_aarch64" ;; \
      *) echo "Unsupported architecture: ${TARGETARCH}" && exit 1 ;; \
    esac \
    && curl -fsSL \
      "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux${YTDLP_ARCH}" \
      -o /usr/local/bin/yt-dlp \
    && chmod +x /usr/local/bin/yt-dlp

ENV LD_LIBRARY_PATH=/opt/ffmpeg/lib
ENV YOUTUBE_DL_DIR=/usr/local/bin

# Sanity check the installed tools in a single layer
RUN ffmpeg -version && ffprobe -version && yt-dlp --version

# Copy built app from builder (no spago/purescript/esbuild, no frontend src)
COPY --from=builder /usr/src/minsi/public ./public
COPY --from=builder /usr/src/minsi/backend/output ./backend/output
COPY --from=builder /usr/src/minsi/backend/run.js ./backend/
COPY --from=builder /usr/src/minsi/backend/package.json ./backend/
COPY --from=builder /usr/src/minsi/backend/package-lock.json* ./backend/
COPY --from=builder /usr/src/minsi/backend/node_modules ./backend/node_modules
COPY --from=builder /usr/src/minsi/backend/start-services.sh ./backend/
COPY --from=builder /usr/src/minsi/punctuation-service ./punctuation-service

# punctuators depends on torch, but only the onnxruntime model is used and there is no GPU:
# install the CPU-only torch wheel first so pip doesn't pull the CUDA stack (~5GB).
RUN python3 -m venv /usr/src/minsi/punctuation-service/.venv \
    && /usr/src/minsi/punctuation-service/.venv/bin/pip install --no-cache-dir torch --extra-index-url https://download.pytorch.org/whl/cpu \
    && /usr/src/minsi/punctuation-service/.venv/bin/pip install --no-cache-dir -r /usr/src/minsi/punctuation-service/requirements.txt \
    && chmod +x /usr/src/minsi/backend/start-services.sh

WORKDIR /usr/src/minsi/backend

ENV MINSI_PUNCTUATION_SERVICE_URL=http://127.0.0.1:8090/restore
ENV MINSI_PUNCTUATION_HOST=127.0.0.1
ENV MINSI_PUNCTUATION_PORT=8090
ENV MINSI_PUNCTUATION_PYTHON=/usr/src/minsi/punctuation-service/.venv/bin/python

EXPOSE 8080
CMD ["./start-services.sh"]
