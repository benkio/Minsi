-- | Pure parsers turning each provider's raw reply into 'TimedWord's on the
-- | clip's own timeline (#188). Times are rounded down to whole milliseconds.
module AutoSub.Parsers
  ( parseGemini
  , parseWhisperCpp
  , parseJson3
  ) where

import Prelude

import AutoSub.Types (TimedWord)
import Control.Alternative (guard)
import Data.Array (catMaybes, filter, length, mapMaybe, mapWithIndex, (!!))
import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (sum)
import Data.Int (floor, toNumber)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Number as Number
import Data.String (Pattern(..), trim)
import Data.String as String
import Yoga.JSON (readJSON)

type GeminiResponse =
  { steps :: Maybe (Array { content :: Maybe (Array { annotations :: Maybe (Array GeminiAnnotation) }) })
  }

type GeminiAnnotation =
  { "type" :: Maybe String
  , text :: Maybe String
  , start_offset :: Maybe String
  , end_offset :: Maybe String
  }

-- | Gemini Interactions reply: the `word_info` annotations, with offsets such
-- | as "0.100s". Fails when there is no word.
parseGemini :: String -> Either String (Array TimedWord)
parseGemini raw = decode (readJSON raw :: _ GeminiResponse) >>= toWords
  where
  toWords response = nonEmpty $ mapMaybe toWord (annotations response)
  nonEmpty words = if Array.null words then Left "gemini returned no word_info annotations" else Right words
  annotations response = do
    step <- fromMaybe [] response.steps
    content <- fromMaybe [] step.content
    fromMaybe [] content.annotations

toWord :: GeminiAnnotation -> Maybe TimedWord
toWord a = do
  kind <- a."type"
  text <- trim <$> a.text
  start <- a.start_offset >>= seconds
  end <- a.end_offset >>= seconds
  guard (kind == "word_info" && text /= "")
  pure { text, startMs: start, endMs: end, confidence: Nothing }
  where
  seconds s = (\n -> floor (n * 1000.0)) <$> Number.fromString (fromMaybe s (String.stripSuffix (Pattern "s") s))

type WhisperSegment =
  { text :: String
  , offsets :: { from :: Number, to :: Number }
  , tokens :: Maybe (Array { text :: String, p :: Maybe Number })
  }

type WhisperResponse = { transcription :: Array WhisperSegment }

-- | whisper.cpp `-ojf -ml 1` output: one word per entry, offsets in ms. A
-- | word's confidence is the mean probability of its non-special tokens.
parseWhisperCpp :: String -> Either String (Array TimedWord)
parseWhisperCpp raw = mapMaybe whisperWord <<< _.transcription <$> decode (readJSON raw :: _ WhisperResponse)

whisperWord :: WhisperSegment -> Maybe TimedWord
whisperWord seg = do
  let text = trim seg.text
  guard (text /= "")
  pure { text, startMs: floor seg.offsets.from, endMs: floor seg.offsets.to, confidence: meanProbability seg }

meanProbability :: WhisperSegment -> Maybe Number
meanProbability seg = if Array.null ps then Nothing else Just (sum ps / toNumber (length ps))
  where
  ps = mapMaybe _.p (filter (not <<< isSpecial <<< _.text) (fromMaybe [] seg.tokens))
  isSpecial t = String.take 1 (trim t) == "["

type Json3 = { events :: Maybe (Array Json3Event) }

-- | YouTube json3 captions for a clip cut from a video. `offsetMs` is where
-- | the clip starts inside the video, `durationMs` its length. Automatic
-- | captions carry per-word offsets; manual ones do not, so their words share
-- | the event's span. Words outside the clip are dropped.
parseJson3 :: Int -> Int -> String -> Either String (Array TimedWord)
parseJson3 offsetMs durationMs raw = filter inClip <<< Array.concatMap (eventWords offsetMs) <<< fromMaybe [] <<< _.events <$> decode (readJSON raw :: _ Json3)
  where
  inClip w = w.endMs > 0 && w.startMs < durationMs

type Json3Event =
  { tStartMs :: Maybe Number
  , dDurationMs :: Maybe Number
  , segs :: Maybe (Array Json3Seg)
  }

type Json3Seg = { utf8 :: Maybe String, tOffsetMs :: Maybe Number }

eventWords :: Int -> Json3Event -> Array TimedWord
eventWords offsetMs ev = fromMaybe [] do
  segs <- ev.segs
  base <- ev.tStartMs
  pure $ catMaybes $ mapWithIndex (segWord offsetMs base (fromMaybe 0.0 ev.dDurationMs) segs) segs

-- | A caption segment ends where the next one starts, or with its event.
segWord :: Int -> Number -> Number -> Array Json3Seg -> Int -> Json3Seg -> Maybe TimedWord
segWord offsetMs base span segs i seg = do
  let text = trim (fromMaybe "" seg.utf8)
  guard (text /= "")
  let
    start = base + fromMaybe 0.0 seg.tOffsetMs
    next = maybe (base + span) (base + _) (segs !! (i + 1) >>= _.tOffsetMs)
    shift x = floor x - offsetMs
  pure { text, startMs: max 0 (shift start), endMs: shift (max next start), confidence: Nothing }

decode :: forall e a. Show e => Either e a -> Either String a
decode = case _ of
  Left e -> Left ("invalid JSON: " <> show e)
  Right a -> Right a
