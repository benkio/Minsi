module Handlers.Inputs.CutRangeHandler where

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_cutEnd, _cutStart, _uploadLocalFile)
import Components.HtmlIdAndClasses (cutEndId, cutStartId)
import Handlers.InputVideo.CutButtonsHandlers (markEndExplicit)
import Data.Lens (view)
import Data.Validation.Semigroup (validation)
import Effect (Effect)
import Effect.Console (log)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.ValidationErrors (toMap)
import Prelude
import Handlers.Inputs.CutRangeSummary (refreshCutRangeSummary)
import Validations.DurationRangeValidation (durationRangeValidation)
import Validations.Number (flooredValueAsNumber)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLInputElement as HI

setCutRangeHandlers :: Effect Unit
setCutRangeHandlers = genericErrorsHandler $ do
  components <- loadComponents
  let
    cutStart = view _cutStart components
    cutEnd = view _cutEnd components
    uploadLocalFile = view _uploadLocalFile components
  cutStartEvL <- eventListener (rangeToNumberListenerStart cutStart cutEnd uploadLocalFile)
  cutEndEvL <- eventListener (rangeToNumberListenerEnd cutStart cutEnd uploadLocalFile)
  addEventListener E.input cutStartEvL false (toEventTarget (HI.toElement cutStart))
  addEventListener E.change cutStartEvL false (toEventTarget (HI.toElement cutStart))
  addEventListener E.input cutEndEvL false (toEventTarget (HI.toElement cutEnd))
  addEventListener E.change cutEndEvL false (toEventTarget (HI.toElement cutEnd))
  refreshCutRangeSummary
  pure unit

-- When start range changes, update start number input if durationRangeValidation is satisfied
rangeToNumberListenerStart :: HI.HTMLInputElement -> HI.HTMLInputElement -> HI.HTMLInputElement -> Event -> Effect Unit
rangeToNumberListenerStart cutStart cutEnd uploadLocalFile _ = genericErrorsHandler $ do
  refreshCutRangeSummary
  start <- flooredValueAsNumber cutStartId cutStart
  end <- flooredValueAsNumber cutEndId cutEnd
  validation
    (\errs -> throwMinsiError (InvalidInputs (toMap errs)))
    (\_ -> log "[CutRangeHandler] set the uploadLocalFile to true" *> HI.setChecked true uploadLocalFile)
    (durationRangeValidation cutStartId start end)

-- When end range changes, update end number input if durationRangeValidation is satisfied
rangeToNumberListenerEnd :: HI.HTMLInputElement -> HI.HTMLInputElement -> HI.HTMLInputElement -> Event -> Effect Unit
rangeToNumberListenerEnd cutStart cutEnd uploadLocalFile _ = genericErrorsHandler $ do
  -- an End typed by hand is never automatic, so a later URL keeps it
  markEndExplicit cutEnd
  refreshCutRangeSummary
  start <- flooredValueAsNumber cutStartId cutStart
  end <- flooredValueAsNumber cutEndId cutEnd
  validation
    (\errs -> throwMinsiError (InvalidInputs (toMap errs)))
    (\_ -> log "[CutRangeHandler] set the uploadLocalFile to true" *> HI.setChecked true uploadLocalFile)
    (durationRangeValidation cutEndId start end)
