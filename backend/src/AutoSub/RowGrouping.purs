-- | The shared row-grouping step (#188): every provider's timed words go
-- | through it. 2 to 6 words per row, split on punctuation and on pauses over
-- | 'pauseSplitMs', a small end pad, the default subtitle style, and the
-- | lowest word confidence carried by the row.
module AutoSub.RowGrouping where

import Prelude

import AutoSub.Types (DraftRow, TimedWord)
import Data.Array (foldl, last, length, snoc, unsnoc)
import Data.Array as Array
import Data.Foldable (minimum)
import Data.Int (toNumber)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.String (joinWith)
import Data.String.CodeUnits (takeRight)
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Subtitle(..))

minWordsPerRow :: Int
minWordsPerRow = 2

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

-- | Splits words into rows of words. A row closes at 'maxWordsPerRow', and at
-- | a punctuation or pause boundary once it holds 'minWordsPerRow' (a
-- | boundary never leaves a one-word row). A trailing one-word row joins the
-- | previous row, or takes a word from it when that is full.
chunkWords :: Array TimedWord -> Array (Array TimedWord)
chunkWords = fixTail <<< finish <<< foldl step { done: [], current: [] }
  where
  step acc w =
    let
      afterPause = case last acc.current of
        Just prev | length acc.current >= minWordsPerRow, w.startMs - prev.endMs > pauseSplitMs ->
          { done: snoc acc.done acc.current, current: [] }
        _ -> acc
      current = snoc afterPause.current w
    in
      if length current >= maxWordsPerRow || (endsPhrase w.text && length current >= minWordsPerRow) then
        { done: snoc afterPause.done current, current: [] }
      else
        { done: afterPause.done, current }
  finish acc = if Array.null acc.current then acc.done else snoc acc.done acc.current
  fixTail rows = case unsnoc rows of
    Just { init, last: lone } | length lone < minWordsPerRow ->
      case unsnoc init of
        Just { init: before, last: prev } ->
          if length prev < maxWordsPerRow then snoc before (prev <> lone)
          else case unsnoc prev of
            Just { init: keep, last: moved } -> before <> [ keep, [ moved ] <> lone ]
            Nothing -> rows
        Nothing -> rows
    _ -> rows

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
      padded = lastEnd + endPadMs
      end = case nextStart of
        Just ns | ns >= lastEnd -> min padded ns
        _ -> padded
    in
      { subtitle: Subtitle
          { videoPosition: DurationRange { start: Milliseconds (toNumber start), end: Milliseconds (toNumber end) }
          , value: joinWith " " (_.text <$> ws)
          , font: Impact
          , fontSize: 36
          , color: White
          , screenPosition: Bottom
          }
      , confidence: minimum (Array.mapMaybe _.confidence ws)
      }
