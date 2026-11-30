module Handlers.InputVideo.InputSourceHandler where

import Prelude

import Components.HtmlComponents (HtmlInputs(..), loadComponents, setInputSource, youtubeUrlInputSourceValue)
import Components.HtmlComponents.Lenses (_inputSource)
import Data.Lens (view)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS

setInputSourceHandler :: Effect Unit
setInputSourceHandler = genericErrorsHandler $ do
  components <- loadComponents
  let
    inputs = components.htmlInputs
    inputSource = view _inputSource components
    inputSourceEventTarget = toEventTarget (HS.toElement inputSource)
  -- A refresh can restore the source selection without restoring the hidden
  -- file picker. Always start over in the YouTube URL position.
  resetInputSourceToDefault inputs
  inputSourceEvL <- eventListener (inputSourceEventListener inputs)
  addEventListener E.change inputSourceEvL false inputSourceEventTarget

resetInputSourceToDefault :: HtmlInputs -> Effect Unit
resetInputSourceToDefault inputs@(HtmlInputs { youtubeUrl }) = do
  HI.setValue "" youtubeUrl
  setInputSource youtubeUrlInputSourceValue inputs

inputSourceEventListener :: HtmlInputs -> Event -> Effect Unit
inputSourceEventListener inputs@(HtmlInputs { inputSource }) _ = do
  selectedInputSourceValue <- HS.value inputSource
  setInputSource selectedInputSourceValue inputs
