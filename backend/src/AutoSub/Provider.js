import { execFile } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

// Errors starting with "UNAVAILABLE:" mean the provider cannot handle this
// clip (tool missing, no captions); anything else is a failure.
const run = (file, args, timeout) =>
  new Promise((resolve, reject) => {
    execFile(file, args, { timeout, maxBuffer: 64 * 1024 * 1024 }, (err, stdout, stderr) => {
      if (!err) return resolve(stdout);
      if (err.code === "ENOENT") return reject(new Error(`UNAVAILABLE:${file} not found`));
      reject(new Error(`${file} failed: ${(stderr || err.message).slice(0, 300)}`));
    });
  });

const settle = (promise, onOk, onErr) =>
  promise.then(
    (v) => onOk(v)(),
    (e) => onErr(e instanceof Error ? e.message : String(e))()
  );

const withTempDir = async (f) => {
  const dir = mkdtempSync(join(tmpdir(), "minsi-autosub-"));
  try {
    return await f(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
};

export const _postGemini = (url) => (apiKey) => (body) => (timeout) => (onOk) => (onErr) => () => {
  settle(
    fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey },
      body,
      signal: AbortSignal.timeout(timeout),
    }).then(async (res) => {
      const text = await res.text();
      if (!res.ok) throw new Error(`gemini HTTP ${res.status}: ${text.slice(0, 300)}`);
      return text;
    }),
    onOk,
    onErr
  );
};

export const _whisper = (ffmpeg) => (binary) => (model) => (audio) => (language) => (timeout) => (onOk) => (onErr) => () => {
  settle(
    withTempDir(async (dir) => {
      const wav = join(dir, "a.wav");
      await run(ffmpeg, ["-v", "error", "-i", audio, "-ar", "16000", "-ac", "1", "-y", wav], timeout);
      await run(binary, ["-m", model, "-f", wav, "-l", language, "-ojf", "-ml", "1", "-sow", "-of", join(dir, "out")], timeout);
      return readFileSync(join(dir, "out.json"), "utf8");
    }),
    onOk,
    onErr
  );
};

export const _captions = (ytdlp) => (url) => (language) => (timeout) => (onOk) => (onErr) => () => {
  settle(
    withTempDir(async (dir) => {
      await run(ytdlp, ["--skip-download", "--write-subs", "--write-auto-subs", "--sub-langs", language, "--sub-format", "json3", "-o", join(dir, "s"), url], timeout);
      const file = readdirSync(dir).filter((f) => f.endsWith(".json3")).sort()[0];
      if (!file) throw new Error("UNAVAILABLE:the video has no captions in this language");
      return readFileSync(join(dir, file), "utf8");
    }),
    onOk,
    onErr
  );
};

export const _readBase64 = (path) => () => readFileSync(path).toString("base64");
