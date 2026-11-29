import NodeID3 from "node-id3";

// PureScript models an absent cover as Nullable null; omit it so node-id3
// never sees an `image` field it cannot parse.
const normalizeTags = (tags) => {
  const result = { ...tags };
  if (result.image === null || result.image === undefined) {
    delete result.image;
  }
  return result;
};

// node-id3 exposes both sync and Promise-based APIs. The backend uses the
// Promise one so failures propagate into PureScript's Aff as errors. `update`
// keeps frames already in the MP3 (e.g. a cover) instead of dropping them.
export const _writeId3Tags =
  (tags) =>
  (filename) =>
  (onError) =>
  (onSuccess) =>
  () => {
    NodeID3.Promise.update(normalizeTags(tags), filename)
      .then(() => onSuccess())
      .catch((err) => onError(err instanceof Error ? err.message : String(err))());
  };

// node-id3 also accepts a Buffer as the write target, which lets the tests
// verify the tags (including APIC artwork) without a real MP3 file on disk.
export const _writeId3TagsToBuffer = (tags) => (buffer) => NodeID3.write(normalizeTags(tags), buffer);

export const _readId3Tags = (buffer) => {
  const tags = NodeID3.read(buffer);
  if (!tags.image) {
    tags.image = null;
  }
  return tags;
};
