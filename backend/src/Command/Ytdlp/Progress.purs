module Command.Ytdlp.Progress where

import Prelude

import Command.Ytdlp.Types (ProgressHandler)
import Data.Array (unsnoc)
import Data.Array.NonEmpty as NEA
import Data.Either (Either(..))
import Data.Foldable (traverse_)
import Data.Maybe (Maybe(..))
import Data.Number as Number
import Data.String (trim)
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

percentRegex :: Regex
percentRegex = unsafeRegex "(\\d+(?:\\.\\d+)?)%" noFlags

lineSeparators :: Regex
lineSeparators = unsafeRegex "\\r?\\n|\\r" global

parsePercent :: String -> Maybe Number
parsePercent line = case match percentRegex line of
  Nothing -> Nothing
  Just captures -> case NEA.toArray captures of
    [ _, Just value ] -> Number.fromString value
    _ -> Nothing

-- | Buffer stream chunks into lines and forward each non-empty line with its
-- | parsed percentage (when present). stderr is used so streaming stdout is
-- | never consumed before the HTTP response pipe is attached.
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
