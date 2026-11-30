import youtubedl from "youtube-dl-exec";

import { _onYtdlpResult, _spawnStreamingYtdlp } from "../../src/Command/Ytdlp.js";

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
  _spawnStreamingYtdlp(url)(flags)();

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

import { PassThrough } from "node:stream";

export const _passThrough = () => new PassThrough();
export const _write = (stream) => (text) => () => { stream.write(text); };
export const _end = (stream) => () => { stream.end(); };
