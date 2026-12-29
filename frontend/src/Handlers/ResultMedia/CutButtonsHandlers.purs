module Handlers.ResultMedia.CutButtonsHandlers where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_cutEnd, _cutStart, _setResultCutEndButton, _setResultCutStartButton, _uploadLocalFile)
import Components.HtmlIdAndClasses (cutEndId, cutStartId)
import Handlers.InputVideo.CutButtonsHandlers (markEndExplicit)
import Data.Lens (view)
import Data.Int (round)
import Data.Maybe (fromMaybe)
import Data.Validation.Semigroup (validation)
import Effect (Effect)
import Effect.Console (log)
import Handlers.Inputs.CutRangeSummary (refreshCutRangeSummary)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Handlers.ResultMedia.MediaSrc (getMediaElement)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.RenderedResult (getRenderedResult)
import Model.ResultTrim (trimEndFromResult, trimStartFromResult)
import Model.ValidationErrors (toMap)
import Validations.DurationRangeValidation (durationRangeValidation)
import Validations.Number (flooredValueAsNumber)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLMediaElement (HTMLMediaElement, currentTime, duration)

setResultCutButtonsHandlers :: Effect Unit
setResultCutButtonsHandlers = genericErrorsHandler $ do
  components <- loadComponents
  let
    setResultCutStartButton = view _setResultCutStartButton components
    setResultCutEndButton = view _setResultCutEndButton components
    cutStart = view _cutStart components
    cutEnd = view _cutEnd components
    uploadLocalFile = view _uploadLocalFile components
  media <- getMediaElement components
  startButtonEvL <- eventListener (setResultCutStartButtonEvL media cutStart cutEnd uploadLocalFile)
  endButtonEvL <- eventListener (setResultCutEndButtonEvL media cutStart cutEnd uploadLocalFile)
  addEventListener E.click startButtonEvL false (toEventTarget (HB.toElement setResultCutStartButton))
  addEventListener E.click endButtonEvL false (toEventTarget (HB.toElement setResultCutEndButton))

setResultCutStartButtonEvL :: HTMLMediaElement -> HI.HTMLInputElement -> HI.HTMLInputElement -> HI.HTMLInputElement -> Event -> Effect Unit
setResultCutStartButtonEvL media cutStart cutEnd uploadLocalFile _ = genericErrorsHandler do
  log "[ResultMedia] set result cut start button clicked"
  start <- flooredValueAsNumber cutStartId cutStart
  end <- flooredValueAsNumber cutEndId cutEnd
  currentTime <- currentTime media
  rendered <- getRenderedResult
  let newStart = trimStartFromResult (fromMaybe { cutStartMs: start, cutEndMs: end, playbackSpeed: 1.0 } rendered) (currentTime * 1000.0)
  validation
    (\errs -> throwMinsiError (InvalidInputs (toMap errs)))
    (\_ -> log "[ResultMedia] set the uploadLocalFile to true" *> HI.setChecked true uploadLocalFile *> HI.setValue (show (round newStart)) cutStart *> refreshCutRangeSummary)
    (durationRangeValidation cutStartId newStart end)

setResultCutEndButtonEvL :: HTMLMediaElement -> HI.HTMLInputElement -> HI.HTMLInputElement -> HI.HTMLInputElement -> Event -> Effect Unit
setResultCutEndButtonEvL media cutStart cutEnd uploadLocalFile _ = genericErrorsHandler do
  log "[ResultMedia] set result cut end button clicked"
  start <- flooredValueAsNumber cutStartId cutStart
  end <- flooredValueAsNumber cutEndId cutEnd
  currentTime <- currentTime media
  duration <- duration media
  rendered <- getRenderedResult
  let newEnd = trimEndFromResult (fromMaybe { cutStartMs: start, cutEndMs: end, playbackSpeed: 1.0 } rendered) (duration * 1000.0) (currentTime * 1000.0)
  validation
    (\errs -> throwMinsiError (InvalidInputs (toMap errs)))
    (\_ -> log "[ResultMedia] set the uploadLocalFile to true" *> HI.setChecked true uploadLocalFile *> HI.setValue (show (round newEnd)) cutEnd *> markEndExplicit cutEnd *> refreshCutRangeSummary)
    (durationRangeValidation cutEndId start newEnd)
