-- | Pure parsers turning each provider's raw reply into 'TimedWord's on the
-- | clip's own timeline (#188). Times are rounded down to whole milliseconds.
module AutoSub.Parsers
  ( parseGemini
  , parseWhisperCpp
  , parseJson3
  ) where

import Prelude

import AutoSub.Types (TimedWord)
import Data.Array (catMaybes, filter, length, mapMaybe, mapWithIndex, (!!))
import Data.Array as Array
import Data.Either (Either(..))
import Data.Foldable (sum)
import Data.Int (floor, toNumber)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Number as Number
import Data.String (stripPrefix, trim, Pattern(..))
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
parseGemini raw = do
  response <- decode (readJSON raw :: _ GeminiResponse)
  let
    annotations = Array.concatMap (fromMaybe [] <<< _.annotations)
      (Array.concatMap (fromMaybe [] <<< _.content) (fromMaybe [] response.steps))
    words = mapMaybe toWord annotations
  if Array.null words then Left "gemini returned no word_info annotations" else Right words
  where
  toWord a = do
    t <- a."type"
    text <- trim <$> a.text
    start <- a.start_offset >>= seconds
    end <- a.end_offset >>= seconds
    if t == "word_info" && text /= "" then Just { text, startMs: start, endMs: end, confidence: Nothing } else Nothing
  seconds s = (\n -> floor (n * 1000.0)) <$> (Number.fromString (fromMaybe s (String.stripSuffix (Pattern "s") s)))

type WhisperResponse =
  { transcription ::
      Array
        { text :: String
        , offsets :: { from :: Number, to :: Number }
        , tokens :: Maybe (Array { text :: String, p :: Maybe Number })
        }
  }

-- | whisper.cpp `-ojf -ml 1` output: one word per entry, offsets in ms. A
-- | word's confidence is the mean probability of its non-special tokens.
parseWhisperCpp :: String -> Either String (Array TimedWord)
parseWhisperCpp raw = do
  doc <- decode (readJSON raw :: _ WhisperResponse)
  pure $ mapMaybe toWord doc.transcription
  where
  toWord seg =
    let
      text = trim seg.text
      ps = catMaybes $ map _.p $ filter (\t -> not (isSpecial t.text)) (fromMaybe [] seg.tokens)
      confidence = if Array.null ps then Nothing else Just (sum ps / toNumber (length ps))
    in
      if text == "" then Nothing
      else Just { text, startMs: floor seg.offsets.from, endMs: floor seg.offsets.to, confidence }
  isSpecial t = stripPrefix (Pattern "[") (String.trim t) /= Nothing

type Json3 =
  { events ::
      Maybe
        ( Array
            { tStartMs :: Maybe Number
            , dDurationMs :: Maybe Number
            , segs :: Maybe (Array { utf8 :: Maybe String, tOffsetMs :: Maybe Number })
            }
        )
  }

-- | YouTube json3 captions for a clip cut from a video. `offsetMs` is where
-- | the clip starts inside the video, `durationMs` its length. Automatic
-- | captions carry per-word offsets; manual ones do not, so their words share
-- | the event's span. Words outside the clip are dropped.
parseJson3 :: Int -> Int -> String -> Either String (Array TimedWord)
parseJson3 offsetMs durationMs raw = do
  doc <- decode (readJSON raw :: _ Json3)
  let
    words = Array.concatMap eventWords (fromMaybe [] doc.events)
    inClip w = w.endMs > 0 && w.startMs < durationMs
  pure $ filter inClip words
  where
  eventWords ev = case ev.segs, ev.tStartMs of
    Just segs, Just base ->
      let
        span = fromMaybe 0.0 ev.dDurationMs
      in
        catMaybes $ mapWithIndex
          ( \i seg ->
              let
                text = trim (fromMaybe "" seg.utf8)
                start = base + fromMaybe 0.0 seg.tOffsetMs
                next = case segs !! (i + 1) >>= _.tOffsetMs of
                  Just o -> base + o
                  Nothing -> base + span
                shift x = floor x - offsetMs
              in
                if text == "" then Nothing
                else Just { text, startMs: max 0 (shift start), endMs: shift (max next start), confidence: Nothing }
          )
          segs
    _, _ -> []

decode :: forall e a. Show e => Either e a -> Either String a
decode = case _ of
  Left e -> Left ("invalid JSON: " <> show e)
  Right a -> Right a
