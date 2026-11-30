module Command.Ytdlp.Progress where

import Prelude

import Command.Ytdlp.Types (ProgressEvent(..), ProgressHandler)
import Data.Array (null, uncons, unsnoc)
import Data.Array as Array
import Data.Array.NonEmpty as NEA
import Data.Either (Either(..), hush)
import Data.Foldable (foldl, traverse_)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Number as Number
import Data.String (Pattern(..), drop, indexOf, length, trim)
import Data.String.Regex (Regex, match, split)
import Data.String.Regex.Flags (global, noFlags)
import Data.String.Regex.Unsafe (unsafeRegex)
import Effect (Effect)
import Effect.Ref as Ref
import Node.Buffer (Buffer)
import Node.EventEmitter (on_)
import Node.Stream (Readable)
import Node.Stream as Stream
import Yoga.JSON (readJSON)

-- | Longest unterminated line kept between chunks.
maxPartialLine :: Int
maxPartialLine = 65536

lineSeparators :: Regex
lineSeparators = unsafeRegex "\\r?\\n|\\r" global

foreign import data Decoder :: Type
foreign import _newDecoder :: Effect Decoder
foreign import _decodeChunk :: Decoder -> Buffer -> Effect String
foreign import _decodeEnd :: Decoder -> Effect String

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

-- | Download events never reach 100%: video and audio are separate streams and
-- | the size of a stream is unknown until it starts, so a finished first stream
-- | must not look like completion. The caller reports completion by clearing or
-- | replacing the step.
-- |
-- | Known limitation: for a non-sectioned video+audio download the bar holds at
-- | this ceiling while the later stream downloads (yt-dlp's progress template does
-- | not expose the sizes of the not-yet-started streams). Compute downloads are
-- | always sectioned, which uses ffmpeg time and is unaffected.
progressCeiling :: Number
progressCeiling = 99.0

clampPercent :: Number -> Number
clampPercent = max 0.0 <<< min progressCeiling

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

-- | Classify one output line, parsing it exactly once. Only the structured
-- | progress template and ffmpeg stats are recognised; free-form yt-dlp text is
-- | deliberately ignored so unrelated `NN%` tokens are never mistaken for
-- | progress. ffmpeg stats need the section length to become a percentage.
classifyLine :: Maybe Number -> String -> Maybe ProgressSignal
classifyLine sectionSeconds line = case stripMarker line of
  Just json -> StreamSignal <$> parseStreamStats json
  Nothing -> case sectionSeconds, parseFfmpegSeconds line of
    Just duration, Just elapsed | duration > 0.0 -> Just (PercentSignal (elapsed * 100.0 / duration))
    _, _ -> Nothing

-- | Turn raw output lines into one overall, never-decreasing percentage.
-- | `sectionSeconds` is the requested section length. Every reported value goes
-- | through the same clamp. Create one per subprocess so a retry starts fresh.
aggregateProgress :: Maybe Number -> ProgressHandler -> Effect (String -> Effect Unit)
aggregateProgress sectionSeconds onProgress = do
  streams <- Ref.new (Map.empty :: Map.Map String StreamStats)
  highest <- Ref.new 0.0
  let
    emit percent = do
      previous <- Ref.read highest
      let next = max previous (clampPercent percent)
      Ref.write next highest
      onProgress (ProgressUpdate next)
  pure \raw -> case classifyLine sectionSeconds raw of
    Nothing -> pure unit
    Just (PercentSignal percent) -> emit percent
    -- Events without a filename all belong to the same (single) download.
    Just (StreamSignal stats) -> do
      Ref.modify_ (Map.insert stats.filename stats) streams
      totals <- foldl addStream { downloaded: 0.0, total: 0.0 } <<< Map.values <$> Ref.read streams
      emit (totals.downloaded * 100.0 / totals.total)

addStream :: { downloaded :: Number, total :: Number } -> StreamStats -> { downloaded :: Number, total :: Number }
addStream acc stats = { downloaded: acc.downloaded + stats.downloaded, total: acc.total + stats.total }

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
  discarding <- Ref.new false
  -- Decode with a persistent decoder so a multi-byte character split across
  -- chunks is never corrupted, without touching the stream's own encoding.
  decoder <- _newDecoder
  on_ Stream.dataHEither (consume decoder buffer discarding) stream
  on_ Stream.endH (flush decoder buffer discarding) stream
  where
  chunkText decoder chunk = case chunk of
    Left bytes -> _decodeChunk decoder bytes
    Right text -> pure text

  consume decoder buffer discarding chunk = do
    text <- chunkText decoder chunk
    skipping <- Ref.read discarding
    if skipping then
      -- Still inside an oversized line: drop everything up to its terminator.
      case uncons (split lineSeparators text) of
        Just { tail } | not (null tail) -> do
          Ref.write false discarding
          feed buffer discarding tail
        _ -> pure unit
    else do
      previous <- Ref.read buffer
      feed buffer discarding (split lineSeparators (previous <> text))

  -- Emit every complete line; keep the trailing partial one, unless it is too
  -- long to be progress output (then discard it up to its terminator instead
  -- of re-concatenating an ever-growing string on every chunk).
  feed buffer discarding parts = case unsnoc parts of
    Nothing -> pure unit
    Just { init: lines, last: rest } -> do
      traverse_ emitLine lines
      if length rest > maxPartialLine then do
        Ref.write "" buffer
        Ref.write true discarding
      else Ref.write rest buffer

  flush decoder buffer discarding = do
    skipping <- Ref.read discarding
    tailText <- _decodeEnd decoder
    previous <- Ref.read buffer
    let rest = previous <> tailText
    unless skipping (emitLine rest)
    Ref.write "" buffer

  emitLine line = when (trim line /= "") $ onLine line
