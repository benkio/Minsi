import { spawn } from "node:child_process";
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

// ffmpeg stats lines ("frame=... time=... bitrate=...") are progress, not
// diagnostics; they would crowd the real error out of the bounded stderr tail.
const ffmpegStats = /[^\r\n]*\bbitrate=[^\r\n]*[\r\n]*/g;
export const _stripFfmpegStats = (value) => value.replace(ffmpegStats, "");

// Keep diagnostics bounded for long-running downloads.
const appendBounded = (current, chunk) => {
  const next = current + _stripFfmpegStats(chunk.toString());
  return next.length > 65536 ? next.slice(-65536) : next;
};

// Streaming downloads use a direct spawn: tinyspawn buffers every stdout
// chunk, which would retain the whole video in memory until the process ends.
// The returned object keeps the same shape the PureScript side expects, but
// never attaches a listener to stdout.
const streamingResult = (subprocess, command) => {
  let stderr = "";
  subprocess.stderr?.on("data", chunk => {
    stderr = appendBounded(stderr, chunk);
  });

  const done = new Promise((resolve, reject) => {
    const rejectWith = (cause, exitCode) => {
      const error = cause instanceof Error ? cause : new Error(text(cause?.message) || stderr);
      Object.assign(error, { stdout: "", stderr, exitCode: exitCode || 1, command });
      reject(error);
    };
    subprocess.once("error", error => rejectWith(error, 1));
    subprocess.once("close", (exitCode, signal) => {
      if (exitCode === 0) {
        resolve({ stdout: "", stderr, exitCode: 0, command, signalCode: signal });
      } else {
        rejectWith(
          new Error(stderr || `[yt-dlp] exited with ${signal ?? exitCode}`),
          code(exitCode)
        );
      }
    });
  });
  done.catch(() => {});
  return Object.assign(done, {
    stdout: subprocess.stdout,
    stderr: subprocess.stderr,
    pid: subprocess.pid,
    kill: signal => subprocess.kill(signal)
  });
};

// tinyspawn returns a Promise with the child process attached. Observe an
// early rejection here; the PureScript side attaches its own wait handler.
export const _execYtdlp = (url) => (flags) => () => {
  const subprocess = youtubedl.exec(url, flags, {
    stdio: [ "ignore", "pipe", "pipe" ]
  });
  subprocess.catch(() => {});
  return subprocess;
};

export const _spawnStreamingYtdlp = (url) => (flags) => () => {
  const binary = youtubedl.constants.YOUTUBE_DL_PATH;
  const args = [ ...youtubedl.args(flags), "--", url ];
  const command = [ binary, ...args ].join(" ");
  try {
    return streamingResult(
      spawn(binary, args, { stdio: [ "ignore", "pipe", "pipe" ] }),
      command
    );
  } catch (cause) {
    const error = Object.assign(
      cause instanceof Error ? cause : new Error(text(cause)),
      { stdout: "", stderr: "", exitCode: 1, command }
    );
    const rejected = Promise.reject(error);
    rejected.catch(() => {});
    return Object.assign(rejected, {
      stdout: null,
      stderr: null,
      pid: null,
      kill: () => false
    });
  }
};

export const _onYtdlpResult = (subprocess) => (onSuccess) => () => {
  subprocess.then(
    (result) => onSuccess(rawResult(result, false))(),
    (error) => onSuccess(rawResult(error, true))()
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
