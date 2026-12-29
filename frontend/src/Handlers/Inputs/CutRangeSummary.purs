module Handlers.Inputs.CutRangeSummary where

import Prelude

import Components.HtmlIdAndClasses (cutEndClockId, cutEndId, cutRangeSummaryId, cutStartClockId, cutStartId)
import Conversion.Time (formatClock)
import Data.Foldable (traverse_)
import Data.Int (floor)
import Data.Maybe (Maybe)
import Data.Tuple (Tuple(..))
import Data.Number (isNaN)
import Data.Number as Number
import Dom.Window (getDocument)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Effect (Effect)
import Validations.ClipValidation (isValidRange, minRangeGapMs)
import Web.DOM.Element (classList, toNode)
import Web.DOM.DOMTokenList as DTL
import Web.DOM.Node (setTextContent)
import Web.DOM.NonElementParentNode (NonElementParentNode, getElementById)
import Web.HTML.HTMLInputElement as HI

-- | Refreshes the `mm:ss.mmm` hints, the clip length and the inline Start < End warning
-- | under the cut range inputs. Safe to call after any programmatic change of the inputs.
refreshCutRangeSummary :: Effect Unit
refreshCutRangeSummary = do
  doc <- getDocument
  loadInputs doc >>= traverse_ (renderInputs doc)
  refreshApplyAvailability

renderInputs :: NonElementParentNode -> Tuple HI.HTMLInputElement HI.HTMLInputElement -> Effect Unit
renderInputs doc (Tuple startInput endInput) = do
  start <- Number.floor <$> HI.valueAsNumber startInput
  end <- Number.floor <$> HI.valueAsNumber endInput
  renderClocks doc start end
  renderSummary doc start end

loadInputs :: NonElementParentNode -> Effect (Maybe (Tuple HI.HTMLInputElement HI.HTMLInputElement))
loadInputs doc = do
  mStart <- getElementById cutStartId doc
  mEnd <- getElementById cutEndId doc
  pure $ Tuple <$> (mStart >>= HI.fromElement) <*> (mEnd >>= HI.fromElement)

renderClocks :: NonElementParentNode -> Number -> Number -> Effect Unit
renderClocks doc start end = do
  setText cutStartClockId (clock start)
  setText cutEndClockId (clock end)
  where
  setText id text = getElementById id doc >>= traverse_ (setTextContent text <<< toNode)

renderSummary :: NonElementParentNode -> Number -> Number -> Effect Unit
renderSummary doc start end = do
  setText cutRangeSummaryId (summaryText start end)
  setEndInvalid (isInvalidRange start end) doc
  where
  setText id text = getElementById id doc >>= traverse_ (setTextContent text <<< toNode)

clock :: Number -> String
clock n = if isNaN n then "--:--.---" else formatClock n

isComparable :: Number -> Number -> Boolean
isComparable start end = not (isNaN start) && not (isNaN end)

isInvalidRange :: Number -> Number -> Boolean
isInvalidRange start end = isComparable start end && not (isValidRange start end)

summaryText :: Number -> Number -> String
summaryText start end
  | not (isComparable start end) = ""
  | isInvalidRange start end = "⚠ End must be more than " <> show (floor minRangeGapMs) <> " ms after Start"
  | otherwise = "Clip length: " <> formatClock (end - start)

setEndInvalid :: Boolean -> NonElementParentNode -> Effect Unit
setEndInvalid bad doc = getElementById cutEndId doc >>= traverse_ (classList >=> toggleInvalid bad)

toggleInvalid :: Boolean -> DTL.DOMTokenList -> Effect Unit
toggleInvalid true cl = DTL.add cl "is-invalid"
toggleInvalid false cl = DTL.remove cl "is-invalid"
