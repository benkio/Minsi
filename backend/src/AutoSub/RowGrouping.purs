-- | The shared row-grouping step (#188): every provider's timed words go
-- | through it. up to 6 words per row, split on punctuation and on pauses over
-- | 'pauseSplitMs', a small end pad, the default subtitle style, and the
-- | lowest word confidence carried by the row.
module AutoSub.RowGrouping where

import Prelude

import AutoSub.Types (DraftRow, TimedWord)
import Data.Array (foldl, last, snoc)
import Data.Array as Array
import Model.State.SubtitleConstraints (maxSubtitleCharsPerLine)
import Data.Foldable (minimum)
import Data.Int (toNumber)
import Data.Maybe (Maybe, fromMaybe, maybe)
import Data.String (joinWith, length)
import Data.String.CodeUnits (takeRight)
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Subtitle(..))

maxWordsPerRow :: Int
maxWordsPerRow = 6

pauseSplitMs :: Int
pauseSplitMs = 300

endPadMs :: Int
endPadMs = 100

-- | Rows below this confidence are flagged for review by the UI.
lowConfidence :: Number
lowConfidence = 0.5

-- | Characters that end a phrase.
endsPhrase :: String -> Boolean
endsPhrase text = Array.elem (takeRight 1 text) [ ".", ",", ";", ":", "!", "?", "…" ]

-- | Splits words into rows of words. A row closes at 'maxWordsPerRow', after
-- | a word ending in punctuation, and before a word that follows a pause over
-- | 'pauseSplitMs'. A row may hold a single word.
chunkWords :: Array TimedWord -> Array (Array TimedWord)
chunkWords = finish <<< foldl (\acc w -> addWord w (splitOnLength w (splitOnPause w acc))) { done: [], current: [] }
  where
  finish acc = if Array.null acc.current then acc.done else snoc acc.done acc.current

type Chunks =
  { done :: Array (Array TimedWord)
  , current :: Array TimedWord
  }

closeRow :: Chunks -> Chunks
closeRow acc = { done: snoc acc.done acc.current, current: [] }

-- | Closes the open row when the word follows a pause over 'pauseSplitMs'.
splitOnPause :: TimedWord -> Chunks -> Chunks
splitOnPause w acc = maybe acc closeOnPause (last acc.current)
  where
  closeOnPause prev = if w.startMs - prev.endMs > pauseSplitMs then closeRow acc else acc

-- | Closes the open row when the word would push its text past the subtitle
-- | limit ('maxSubtitleCharsPerLine'); Apply refuses longer rows. A word that is
-- | too long on its own stays alone in its row.
splitOnLength :: TimedWord -> Chunks -> Chunks
splitOnLength w acc = if not (Array.null acc.current) && textLength (snoc acc.current w) > maxSubtitleCharsPerLine then closeRow acc else acc

textLength :: Array TimedWord -> Int
textLength = length <<< joinWith " " <<< map _.text

-- | Adds the word, closing the row when it is full or ends a phrase.
addWord :: TimedWord -> Chunks -> Chunks
addWord w acc = if full || endsPhrase w.text then closeRow grown else grown
  where
  grown = acc { current = snoc acc.current w }
  full = Array.length grown.current >= maxWordsPerRow

-- | Groups words into draft rows in the default style. Each row ends
-- | 'endPadMs' after its last word, never past the start of the next row.
groupRows :: Array TimedWord -> Array DraftRow
groupRows words = Array.mapWithIndex toRow chunks
  where
  chunks = chunkWords words
  toRow i ws =
    let
      start = fromMaybe 0 (_.startMs <$> Array.head ws)
      lastEnd = fromMaybe start (_.endMs <$> last ws)
      nextStart = Array.index chunks (i + 1) >>= Array.head <#> _.startMs
    in
      { subtitle: defaultSubtitle start (paddedEnd lastEnd nextStart) (joinWith " " (_.text <$> ws))
      , confidence: minimum (Array.mapMaybe _.confidence ws)
      }

-- | The row end plus the pad, clamped to the next row's start when that does
-- | not precede the end.
paddedEnd :: Int -> Maybe Int -> Int
paddedEnd lastEnd nextStart = maybe padded clamp nextStart
  where
  padded = lastEnd + endPadMs
  clamp ns = if ns >= lastEnd then min padded ns else padded

defaultSubtitle :: Int -> Int -> String -> Subtitle
defaultSubtitle start end value = Subtitle
  { videoPosition: DurationRange { start: Milliseconds (toNumber start), end: Milliseconds (toNumber end) }
  , value
  , font: Impact
  , fontSize: 36
  , color: White
  , screenPosition: Bottom
  }
