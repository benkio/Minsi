module Handlers.Subtitles.SubtitleRangeValidationHandler where

import Prelude

import Components.HTMLTableElement (getRows)
import Dom.HTMLTableRowElement (getEndInput, getStartInput)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_subtitleTable)
import Components.HtmlIdAndClasses (subtitleTableId)
import Data.Lens (view)
import Data.TraversableWithIndex (traverseWithIndex)
import Data.Validation.Semigroup (validation)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.ValidationErrors (toMap)
import Validations.DurationRangeValidation (durationRangeValidation)
import Validations.Number (flooredValueAsNumber)
import Web.DOM.Element (toEventTarget)
import Web.Event.Event (target)
import Web.HTML.HTMLTextAreaElement as HTA
import Data.Maybe (isJust)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLTableElement as HT

setSubtitleRangeValidationHandler :: Effect Unit
setSubtitleRangeValidationHandler = genericErrorsHandler do
  components <- loadComponents
  let subtitleTable = view _subtitleTable components
  evl <- eventListener (subtitleRangeValidationListener subtitleTable)
  addEventListener E.input evl false (toEventTarget (HT.toElement subtitleTable))
  addEventListener E.change evl false (toEventTarget (HT.toElement subtitleTable))

subtitleRangeValidationListener :: HT.HTMLTableElement -> Event -> Effect Unit
subtitleRangeValidationListener subtitleTable ev =
  -- Typing subtitle content must not trigger the timing validation.
  unless (isJust (target ev >>= HTA.fromEventTarget)) (validateAllRows subtitleTable)

validateAllRows :: HT.HTMLTableElement -> Effect Unit
validateAllRows subtitleTable = genericErrorsHandler do
  rows <- getRows subtitleTable
  void $ traverseWithIndex validateRow rows
  where
  validateRow index row = do
    startInput <- getStartInput row
    endInput <- getEndInput row
    start <- flooredValueAsNumber subtitleTableId startInput
    end <- flooredValueAsNumber subtitleTableId endInput
    validation
      (\errs -> throwMinsiError (InvalidInputs (toMap errs)))
      (const (pure unit))
      (durationRangeValidation ("[Subtitle row " <> show index <> "]") start end)
