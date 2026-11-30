import { StringDecoder } from "node:string_decoder";

// A decoder that keeps partial multi-byte characters between chunks, without
// changing the stream's encoding for any other listener.
export const _newDecoder = () => new StringDecoder("utf8");
export const _decodeChunk = (decoder) => (buffer) => () => decoder.write(buffer);
export const _decodeEnd = (decoder) => () => decoder.end();
