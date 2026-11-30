import { spawn } from "node:child_process";
import fs from "node:fs";
import { StringDecoder } from "node:string_decoder";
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

// ffmpeg stats lines ("frame=.. fps=.. q=.. size=.. time=.. bitrate=.. speed=..")
// are progress, not diagnostics. Match their full shape (so a real error that
// merely mentions "bitrate=" survives) and drop them line by line, so the
// bounded tail keeps the real error instead.
const ffmpegStatsLine =
  /^\s*(?:frame=\s*\S+\s+fps=\s*\S+\s+q=\s*\S+\s+)?(?:L?size=\s*\S+\s+)?time=\s*\S+\s+bitrate=\s*\S+/;

// Bounded stderr accumulator: buffers by line (a stats line split across
// chunks is still recognised), decodes UTF-8 across chunk boundaries and keeps
// only the last `limit` characters of the non-stats output.
export const _makeDiagnostics = (limit) => {
  const decoder = new StringDecoder("utf8");
  let kept = "";
  let partial = "";
  const keep = (line) => {
    if (ffmpegStatsLine.test(line)) return;
    kept += line;
    if (kept.length > limit) kept = kept.slice(-limit);
  };
  return {
    push(chunk) {
      const pieces = (partial + (typeof chunk === "string" ? chunk : decoder.write(chunk))).split(/(?<=[\r\n])/);
      const last = pieces[pieces.length - 1];
      partial = last !== undefined && !/[\r\n]$/.test(last) ? pieces.pop() : "";
      if (partial.length > limit) partial = partial.slice(-limit);
      pieces.forEach(keep);
    },
    end() {
      if (partial) keep(partial);
      partial = "";
    },
    value: () => kept
  };
};

// Direct spawns (streaming media, or progress lines on stdout) avoid tinyspawn,
// which buffers every stdout chunk and would retain it until the process ends.
// The returned object keeps the same shape the PureScript side expects, but
// never attaches a listener to stdout, so `stdout` in the result is always "".
const directResult = (subprocess, command) => {
  const diagnostics = _makeDiagnostics(65536);
  subprocess.stderr?.on("data", chunk => diagnostics.push(chunk));

  const done = new Promise((resolve, reject) => {
    const rejectWith = (cause, exitCode) => {
      diagnostics.end();
      const stderr = diagnostics.value();
      const error = cause instanceof Error ? cause : new Error(text(cause?.message) || stderr);
      Object.assign(error, { stdout: "", stderr, exitCode: exitCode || 1, command });
      reject(error);
    };
    subprocess.once("error", error => rejectWith(error, 1));
    subprocess.once("close", (exitCode, signal) => {
      if (exitCode === 0) {
        diagnostics.end();
        const stderr = diagnostics.value();
        resolve({ stdout: "", stderr, exitCode: 0, command, signalCode: signal });
      } else {
        diagnostics.end();
        rejectWith(
          new Error(diagnostics.value() || `[yt-dlp] exited with ${signal ?? exitCode}`),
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

export const _spawnDirectYtdlp = (url) => (flags) => () => {
  const binary = youtubedl.constants.YOUTUBE_DL_PATH;
  const args = [ ...youtubedl.args(flags), "--", url ];
  const command = [ binary, ...args ].join(" ");
  try {
    return directResult(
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
