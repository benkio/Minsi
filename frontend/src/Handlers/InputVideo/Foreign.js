// Thin bindings to the YouTube IFrame API. The decisions (reuse or create the
// player, readiness, fallbacks) live in Foreign.purs.
let player = null;

export const _getPlayer = () => player;

export const _setPlayer = (p) => () => {
  player = p;
};

export const _newPlayer = (config) => () =>
  new YT.Player(config.resultPreviewId, {
    height: config.height,
    width: config.width,
    videoId: config.videoId,
    playerVars: {
      playsinline: 1,
      start: config.startTime,
      loop: 1,
    },
  });

export const _hasMethod = (name) => (p) => typeof p[name] === "function";

export const _currentVideoId = (p) => () => p.getVideoData()?.video_id ?? null;

export const _loadVideoById = (p) => (videoId) => (startSeconds) => () =>
  p.loadVideoById({ videoId, startSeconds });

export const _getCurrentTime = (p) => () => p.getCurrentTime();

export const _getDuration = (p) => () => p.getDuration();

export const _destroy = (p) => () => p.destroy();
