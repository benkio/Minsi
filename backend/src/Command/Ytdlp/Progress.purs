module Command.Ytdlp.Progress where

import Prelude

import Command.Ytdlp.Types (ProgressHandler)
import Data.Array (unsnoc)
import Data.Array as Array
import Data.Array.NonEmpty as NEA
import Data.Either (Either(..), hush)
import Data.Foldable (sum, traverse_)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe)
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
  { filename :: Maybe String
  , downloaded_bytes :: Maybe Number
  , total_bytes :: Maybe Number
  , total_bytes_estimate :: Maybe Number
  }

-- | Byte counters for a single downloaded stream (video and audio are
-- | downloaded separately and each reports its own 0-100%).
type StreamStats =
  { filename :: String
  , downloaded :: Number
  , total :: Number
  }

parseStreamStats :: String -> Maybe StreamStats
parseStreamStats json = do
  progress <- hush (readJSON json :: Either _ ProgressObject)
  downloaded <- progress.downloaded_bytes
  total <- case progress.total_bytes of
    Just t -> Just t
    Nothing -> progress.total_bytes_estimate
  if total <= 0.0 then Nothing
  else Just { filename: fromMaybe "" progress.filename, downloaded, total }

stripMarker :: String -> Maybe String
stripMarker line = case indexOf (Pattern progressMarker) line of
  Just idx -> Just (drop (idx + length progressMarker) line)
  Nothing -> Nothing

-- | Bars never reach 100% from download events alone: video and audio are
-- | separate streams, so a finished first stream must not look like completion.
-- | The caller reports completion by clearing or replacing the step.
progressCeiling :: Number
progressCeiling = 99.0

clampPercent :: Number -> Number
clampPercent = max 0.0 <<< min progressCeiling

parsePercentText :: String -> Maybe Number
parsePercentText line = case match percentRegex line of
  Nothing -> Nothing
  Just captures -> case NEA.toArray captures of
    [ _, Just value ] -> Number.fromString value
    _ -> Nothing

ffmpegTimeRegex :: Regex
ffmpegTimeRegex = unsafeRegex "time=(\\d+):(\\d{2}):(\\d{2}(?:\\.\\d+)?)" noFlags

-- | Elapsed output time reported by an ffmpeg stats line. Sectioned downloads
-- | (`--download-sections`) are delegated to ffmpeg, and yt-dlp only reports a
-- | single final progress object for them.
parseFfmpegSeconds :: String -> Maybe Number
parseFfmpegSeconds line = case match ffmpegTimeRegex line of
  Nothing -> Nothing
  Just captures -> case NEA.toArray captures of
    [ _, Just h, Just m, Just s ] -> do
      hours <- Number.fromString h
      minutes <- Number.fromString m
      seconds <- Number.fromString s
      Just (hours * 3600.0 + minutes * 60.0 + seconds)
    _ -> Nothing

-- | What a single output line tells us about progress.
data ProgressSignal
  = StreamSignal StreamStats
  | PercentSignal Number

-- | Classify one output line, parsing it exactly once. Structured progress
-- | objects win; ffmpeg stats need the section length to become a percentage;
-- | plain `[download]` lines are scraped as a fallback so unrelated `NN%`
-- | tokens in other output are never mistaken for progress.
classifyLine :: Maybe Number -> String -> Maybe ProgressSignal
classifyLine sectionSeconds line = case stripMarker line of
  Just json -> StreamSignal <$> parseStreamStats json
  Nothing -> case sectionSeconds, parseFfmpegSeconds line of
    Just duration, Just elapsed | duration > 0.0 -> Just (PercentSignal (elapsed * 100.0 / duration))
    _, _ | startsWith "[download]" (trim line) -> PercentSignal <$> parsePercentText line
    _, _ -> Nothing
  where
  startsWith prefix text = indexOf (Pattern prefix) text == Just 0

-- | Turn raw output lines into one overall, never-decreasing percentage.
-- | `sectionSeconds` is the requested section length. Every reported value goes
-- | through the same clamp. Create one per subprocess so a retry starts fresh.
aggregateProgress :: Maybe Number -> ProgressHandler -> Effect (String -> Effect Unit)
aggregateProgress sectionSeconds onProgress = do
  streams <- Ref.new (Map.empty :: Map.Map String StreamStats)
  highest <- Ref.new 0.0
  let
    emit raw percent = do
      previous <- Ref.read highest
      let next = max previous (clampPercent percent)
      Ref.write next highest
      onProgress { percent: Just next, raw }
  pure \raw -> case classifyLine sectionSeconds raw of
    Nothing -> pure unit
    Just (PercentSignal percent) -> emit raw percent
    -- Events without a filename all belong to the same (single) download.
    Just (StreamSignal stats) -> do
      Ref.modify_ (Map.insert stats.filename stats) streams
      known <- Array.fromFoldable <<< Map.values <$> Ref.read streams
      emit raw (sum (map _.downloaded known) * 100.0 / sum (map _.total known))

-- | yt-dlp reports file-download progress on stdout, but streaming downloads
-- | use stdout for media, so only stderr may be observed there. ffmpeg stats
-- | always arrive on stderr.
progressStreams :: forall a. Boolean -> Maybe a -> Maybe a -> Array a
progressStreams streaming stdout stderr =
  Array.catMaybes (if streaming then [ stderr ] else [ stdout, stderr ])

-- | Buffer stream chunks into lines and forward each non-empty line. Never
-- | attach this to the stdout of a streaming download: it would be consumed
-- | before the HTTP response pipe is attached (see `progressStreams`).
attachLines :: (String -> Effect Unit) -> Readable () -> Effect Unit
attachLines onLine stream = do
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

  emitLine line = when (trim line /= "") $ onLine line
