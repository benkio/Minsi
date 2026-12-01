module Handlers.Inputs.CutRangeSummary where

import Prelude

import Components.HtmlIdAndClasses (cutEndClockId, cutEndId, cutRangeSummaryId, cutStartClockId, cutStartId)
import Conversion.Time (formatClock)
import Data.Maybe (Maybe(..))
import Data.Number (isNaN)
import Dom.Window (getDocument)
import Effect (Effect)
import Web.DOM.Element (Element, classList, toNode)
import Web.DOM.DOMTokenList as DTL
import Web.DOM.Node (setTextContent)
import Web.DOM.NonElementParentNode (getElementById)
import Web.HTML.HTMLInputElement as HI

-- | Refreshes the `mm:ss.mmm` hints, the clip length and the inline Start < End warning
-- | under the cut range inputs. Safe to call after any programmatic change of the inputs.
refreshCutRangeSummary :: Effect Unit
refreshCutRangeSummary = do
  doc <- getDocument
  mStart <- getElementById cutStartId doc
  mEnd <- getElementById cutEndId doc
  mStartClock <- getElementById cutStartClockId doc
  mEndClock <- getElementById cutEndClockId doc
  mSummary <- getElementById cutRangeSummaryId doc
  case mStart >>= HI.fromElement, mEnd >>= HI.fromElement of
    Just startInput, Just endInput -> do
      start <- HI.valueAsNumber startInput
      end <- HI.valueAsNumber endInput
      setText mStartClock (clock start)
      setText mEndClock (clock end)
      let
        valid = not (isNaN start) && not (isNaN end) && end > start
        invalid = not (isNaN start) && not (isNaN end) && end <= start
        summary
          | valid = "Clip length: " <> formatClock (end - start)
          | invalid = "⚠ End must be after Start"
          | otherwise = ""
      setText mSummary summary
      setInvalid mEnd invalid
    _, _ -> pure unit
  where
  clock n = if isNaN n then "--:--.---" else formatClock n

setText :: Maybe Element -> String -> Effect Unit
setText Nothing _ = pure unit
setText (Just el) t = setTextContent t (toNode el)

setInvalid :: Maybe Element -> Boolean -> Effect Unit
setInvalid Nothing _ = pure unit
setInvalid (Just el) bad = do
  cl <- classList el
  if bad then DTL.add cl "is-invalid" else DTL.remove cl "is-invalid"
