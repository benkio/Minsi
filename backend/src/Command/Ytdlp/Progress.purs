module Command.Ytdlp.Progress where

import Prelude

import Command.Ytdlp.Types (ProgressHandler)
import Data.Array (unsnoc)
import Data.Array.NonEmpty as NEA
import Data.Either (Either(..), hush)
import Data.Foldable (traverse_)
import Data.Maybe (Maybe(..))
import Data.Number as Number
import Data.String (Pattern(..), drop, indexOf, length, trim)
import Data.String.Regex (Regex, match, split)
import Data.String.Regex.Flags (global, noFlags)
import Data.String.Regex.Unsafe (unsafeRegex)
import Effect (Effect)
import Effect.Ref as Ref
import Node.Buffer as Buffer
import Node.Encoding (Encoding(UTF8))
import Node.EventEmitter (on_)
import Node.Stream (Readable)
import Node.Stream as Stream
import Yoga.JSON (readJSON)

percentRegex :: Regex
percentRegex = unsafeRegex "(\\d+(?:\\.\\d+)?)%" noFlags

lineSeparators :: Regex
lineSeparators = unsafeRegex "\\r?\\n|\\r" global

progressMarker :: String
progressMarker = "MINSI_PROGRESS "

type ProgressObject =
  { downloaded_bytes :: Maybe Number
  , total_bytes :: Maybe Number
  , total_bytes_estimate :: Maybe Number
  }

-- | Prefer the structured progress object emitted through `--progress-template`;
-- | fall back to scraping a `NN.N%` token from plain yt-dlp output.
parsePercent :: String -> Maybe Number
parsePercent line = case stripPrefixAt progressMarker line of
  Just json -> parseProgressObject json
  Nothing -> parsePercentText line

parseProgressObject :: String -> Maybe Number
parseProgressObject json = do
  progress <- hush (readJSON json :: Either _ ProgressObject)
  downloaded <- progress.downloaded_bytes
  total <- case progress.total_bytes of
    Just t -> Just t
    Nothing -> progress.total_bytes_estimate
  if total <= 0.0 then Nothing
  else Just (min 100.0 (max 0.0 (downloaded * 100.0 / total)))

stripPrefixAt :: String -> String -> Maybe String
stripPrefixAt marker line = case indexOf (Pattern marker) line of
  Just idx -> Just (drop (idx + length marker) line)
  Nothing -> Nothing

parsePercentText :: String -> Maybe Number
parsePercentText line = case match percentRegex line of
  Nothing -> Nothing
  Just captures -> case NEA.toArray captures of
    [ _, Just value ] -> Number.fromString value
    _ -> Nothing

-- | Buffer stream chunks into lines and forward each non-empty line with its
-- | parsed percentage (when present). Callers must pass stderr for streaming
-- | downloads so stdout is never consumed before the HTTP response pipe is
-- | attached, and stdout for file downloads.
attachProgress :: ProgressHandler -> Readable () -> Effect Unit
attachProgress onProgress stream = do
  buffer <- Ref.new ""
  on_ Stream.dataHEither (consume buffer) stream
  on_ Stream.endH (flush buffer) stream
  where
  chunkText chunk = case chunk of
    Left bytes -> Buffer.toString UTF8 bytes
    Right text -> pure text

  consume buffer chunk = do
    text <- chunkText chunk
    previous <- Ref.read buffer
    case unsnoc (split lineSeparators (previous <> text)) of
      Nothing -> pure unit
      Just { init: lines, last: rest } -> do
        traverse_ emitLine lines
        Ref.write rest buffer

  flush buffer = do
    rest <- Ref.read buffer
    emitLine rest
    Ref.write "" buffer

  emitLine line = when (trim line /= "") $
    onProgress { percent: parsePercent line, raw: line }
