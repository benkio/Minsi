import fs from "node:fs";
import youtubedl from "youtube-dl-exec";

// youtube-dl-exec's default instance resolves the binary from
// YOUTUBE_DL_DIR (Docker) or its bundled bin folder (local installs).
const text = (value) => (typeof value === "string" ? value : "");
const code = (value) => (typeof value === "number" ? value : 0);

const rawResult = (result, failed) => ({
  stdout: text(result?.stdout),
  stderr: text(result?.stderr) || (failed ? text(result?.message) : ""),
  exitCode: failed ? code(result?.exitCode) || 1 : code(result?.exitCode),
  failed,
  command: text(result?.command)
});

// tinyspawn returns a Promise with the child process attached. Observe an
// early rejection here; the PureScript side attaches its own wait handler.
export const _execYtdlp = (url) => (flags) => () => {
  const subprocess = youtubedl.exec(url, flags, {
    stdio: [ "ignore", "pipe", "pipe" ]
  });
  subprocess.catch(() => {});
  return subprocess;
};

export const _onYtdlpResult = (subprocess) => (onSuccess) => () => {
  subprocess.then(
    (result) => onSuccess(rawResult(result, false)),
    (error) => onSuccess(rawResult(error, true))
  );
};

export const _killYtdlp = (signal) => (subprocess) => () => {
  try {
    return !!subprocess?.kill?.(signal);
  } catch (_e) {
    return false;
  }
};

export const _subprocessStdout = (subprocess) => subprocess?.stdout ?? null;
export const _subprocessStderr = (subprocess) => subprocess?.stderr ?? null;
export const _subprocessPid = (subprocess) =>
  typeof subprocess?.pid === "number" ? subprocess.pid : null;

export const _ytdlpConstantsPath = () => youtubedl.constants.YOUTUBE_DL_PATH;
export const _copyFile = (src) => (dest) => () => fs.copyFileSync(src, dest);
