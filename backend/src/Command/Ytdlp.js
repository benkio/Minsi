import youtubedl from "youtube-dl-exec";
import fs from "node:fs";
import process from "node:process";

const toErrorMessage = (err) => {
  if (err instanceof Error) return err.message;
  if (typeof err === "string") return err;
  try {
    return JSON.stringify(err);
  } catch (_e) {
    return String(err);
  }
};

const parseProgressPercent = (line) => {
  const match = line.match(/(\d+(?:\.\d+)?)%/);
  if (!match) return null;
  const value = Number.parseFloat(match[1]);
  return Number.isNaN(value) ? null : value;
};

const attachProgress = (stream, onProgress) => () => {
  if (!stream || !onProgress) return;
  let buffer = "";
  const emitLine = (line) => {
    const percent = parseProgressPercent(line);
    onProgress(percent === null ? null : percent)(line)();
  };
  stream.on("data", (chunk) => {
    buffer += chunk.toString();
    const lines = buffer.split(/\r?\n|\r/);
    buffer = lines.pop() ?? "";
    for (const line of lines) {
      if (line.trim() !== "") emitLine(line);
    }
  });
  stream.on("end", () => {
    if (buffer.trim() !== "") emitLine(buffer);
  });
};

const cleanFlags = (flags) => {
  const out = {};
  if (!flags || typeof flags !== "object") return out;
  for (const [k, v] of Object.entries(flags)) {
    if (v === null || v === undefined) continue;
    out[k] = v;
  }
  return out;
};

export const _runYtdlp = (url) => (flags) => (onProgress) => (onError, onSuccess) => {
  let subprocess;
  try {
    subprocess = youtubedl.exec(url, cleanFlags(flags), { stdio: ["ignore", "pipe", "pipe"] });
  } catch (err) {
    onError(err instanceof Error ? err : new Error(toErrorMessage(err)));
    return (_cancelError, _onCancelerError, onCancelerSuccess) => onCancelerSuccess();
  }

  attachProgress(subprocess.stdout, onProgress)();
  attachProgress(subprocess.stderr, onProgress)();

  subprocess
    .then((result) => {
      onSuccess({
        stdout: result?.stdout ?? "",
        stderr: result?.stderr ?? "",
        exitCode: typeof result?.exitCode === "number" ? result.exitCode : 0,
        failed: result?.failed ?? false,
        command: result?.command ?? "",
      });
    })
    .catch((err) => {
      if (err && typeof err === "object") {
        onSuccess({
          stdout: err.stdout ?? "",
          stderr: err.stderr ?? err.message ?? toErrorMessage(err),
          exitCode: typeof err.exitCode === "number" ? err.exitCode : 1,
          failed: true,
          command: err.command ?? "",
        });
        return;
      }
      onError(err instanceof Error ? err : new Error(toErrorMessage(err)));
    });

  return (_cancelError, _onCancelerError, onCancelerSuccess) => {
    try {
      if (subprocess?.kill) subprocess.kill("SIGTERM");
    } catch (_e) {}
    onCancelerSuccess();
  };
};

export const _execYtdlp = (url) => (flags) => (onProgress) => (onError, onSuccess) => {
  try {
    const subprocess = youtubedl.exec(url, cleanFlags(flags), { stdio: ["ignore", "pipe", "pipe"] });
    // tinyspawn returns a Promise. Observe rejection immediately so a launch
    // failure or early non-zero exit during the caller's startup delay cannot
    // become an unhandled rejection under Node's default policy; _waitSubprocess
    // attaches its own handlers later and still observes the same outcome.
    subprocess.catch(() => {});
    // Attach progress only to stderr: stdout may be piped by callers (streaming downloads).
    attachProgress(subprocess.stderr, onProgress)();
    onSuccess(subprocess);
  } catch (err) {
    onError(err instanceof Error ? err : new Error(toErrorMessage(err)));
  }
  return (_cancelError, _onCancelerError, onCancelerSuccess) => {
    onCancelerSuccess();
  };
};

export const _subprocessStdout = (proc) => proc?.stdout ?? null;
export const _subprocessStderr = (proc) => proc?.stderr ?? null;
export const _subprocessPid = (proc) => (typeof proc?.pid === "number" ? proc.pid : null);

export const _waitSubprocess = (proc) => (onError, onSuccess) => {
  proc
    .then((result) => {
      onSuccess({
        stdout: result?.stdout ?? "",
        stderr: result?.stderr ?? "",
        exitCode: typeof result?.exitCode === "number" ? result.exitCode : 0,
        failed: result?.failed ?? false,
        command: result?.command ?? "",
      });
    })
    .catch((err) => {
      if (err && typeof err === "object") {
        onSuccess({
          stdout: err.stdout ?? "",
          stderr: err.stderr ?? err.message ?? toErrorMessage(err),
          exitCode: typeof err.exitCode === "number" ? err.exitCode : 1,
          failed: true,
          command: err.command ?? "",
        });
        return;
      }
      onError(err instanceof Error ? err : new Error(toErrorMessage(err)));
    });
  return (_cancelError, _onCancelerError, onCancelerSuccess) => {
    try {
      if (proc?.kill) proc.kill("SIGTERM");
    } catch (_e) {}
    onCancelerSuccess();
  };
};

export const _onSubprocessSpawn = (proc) => (onError, onSuccess) => {
  if (!proc || typeof proc.on !== "function") {
    onSuccess(typeof proc?.pid === "number" ? proc.pid : 0);
    return (_cancelError, _onCancelerError, onCancelerSuccess) => onCancelerSuccess();
  }
  let settled = false;
  const onSpawn = () => {
    if (settled) return;
    settled = true;
    cleanup();
    onSuccess(typeof proc.pid === "number" ? proc.pid : 0);
  };
  const onErrorEvent = (err) => {
    if (settled) return;
    settled = true;
    cleanup();
    onError(err instanceof Error ? err : new Error(toErrorMessage(err)));
  };
  const cleanup = () => {
    proc.off?.("spawn", onSpawn);
    proc.off?.("error", onErrorEvent);
  };
  proc.on("spawn", onSpawn);
  proc.on("error", onErrorEvent);
  if (typeof proc.pid === "number" && proc.pid > 0) {
    queueMicrotask(onSpawn);
  }
  return (_cancelError, _onCancelerError, onCancelerSuccess) => {
    cleanup();
    onCancelerSuccess();
  };
};

export const _killSubprocess = (proc) => () => {
  try {
    return !!proc?.kill?.("SIGTERM");
  } catch (_e) {
    return false;
  }
};

export const _ytdlpConstantsPath = () => {
  try {
    return youtubedl?.constants?.YOUTUBE_DL_PATH ?? "";
  } catch (_e) {
    return "";
  }
};

export const processStdout = process.stdout;
export const processStderr = process.stderr;
export const nullJS = null;

export const toForeignFlags = (flags) => flags;

export const _copyFile = (src) => (dest) => () => {
  fs.copyFileSync(src, dest);
};
