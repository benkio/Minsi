import { PassThrough } from "node:stream";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import youtubedl from "youtube-dl-exec";

import { _makeDiagnostics, _onYtdlpResult, _spawnDirectYtdlp } from "../../src/Command/Ytdlp.js";

export const _setYtdlpBinary = (binary) => () => {
  const previous = youtubedl.constants.YOUTUBE_DL_PATH;
  youtubedl.constants.YOUTUBE_DL_PATH = binary;
  return previous;
};

export const _restoreYtdlpBinary = (binary) => () => {
  youtubedl.constants.YOUTUBE_DL_PATH = binary;
};

export const _streamingArgs = (url) => (flags) => () => [
  ...youtubedl.args(flags),
  "--",
  url
];

export const _spawnStreaming = (url) => (flags) => () =>
  _spawnDirectYtdlp(url)(flags)();

export const _stdoutDataListeners = (process) => () =>
  process?.stdout?.listenerCount("data") ?? -1;

export const _collectStdout = (process) => (onSuccess) => (onError) => () => {
  const stdout = process?.stdout;
  if (!stdout) {
    onError(new Error("Missing stdout stream"))();
    return;
  }

  let text = "";
  stdout.on("data", chunk => {
    text += chunk.toString();
  });
  stdout.once("error", error => onError(error)());
  stdout.once("end", () => onSuccess(text)());
};

export const _result = (process) => (onSuccess) => () =>
  _onYtdlpResult(process)(onSuccess)();

export const _passThrough = () => new PassThrough();
export const _write = (stream) => (text) => () => { stream.write(text); };
export const _end = (stream) => () => { stream.end(); };

export const _writeSplitUtf8 = (stream) => (text) => () => {
  const bytes = Buffer.from(text, "utf8");
  stream.write(bytes.subarray(0, bytes.length - 1));
  stream.write(bytes.subarray(bytes.length - 1));
};

export const _diagnosticsFor = (limit) => (chunks) => () => {
  const diagnostics = _makeDiagnostics(limit);
  chunks.forEach(chunk => diagnostics.push(Buffer.from(chunk, "utf8")));
  diagnostics.end();
  return diagnostics.value();
};

// A portable fake yt-dlp: a Node script run through the current Node binary.
export const _fakeYtdlp = (script) => () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "fake-ytdlp-"));
  const file = path.join(dir, "yt-dlp");
  fs.writeFileSync(file, `#!${process.execPath}\n${script}\n`, { mode: 0o755 });
  return file;
};

export const _onceEnd = (stream) => (callback) => () => {
  stream.once("end", () => callback());
};
