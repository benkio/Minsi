import NodeID3 from "node-id3";

// node-id3 exposes both sync and Promise-based APIs. The backend uses the
// Promise one so failures propagate into PureScript's Aff as errors. `update`
// keeps frames already in the MP3 (e.g. a cover) instead of dropping them.
export const _writeId3Tags =
  (tags) =>
  (filename) =>
  (onError) =>
  (onSuccess) =>
  () => {
    NodeID3.Promise.update(tags, filename)
      .then(() => onSuccess())
      .catch((err) => onError(err instanceof Error ? err.message : String(err))());
  };

// node-id3 also accepts a Buffer as the write target, which lets the tests
// verify the tags without a real MP3 file on disk.
export const _writeId3TagsToBuffer = (tags) => (buffer) => NodeID3.write(tags, buffer);

export const _readId3Tags = (buffer) => NodeID3.read(buffer);
