module Handlers.Inputs.ReverseLoopHandler where

import Prelude

import Components.HtmlComponents (HtmlVisualElements(..), loadComponents)
import Components.HtmlComponents.Lenses (_reverseLoop, _uploadLocalFile)
import Data.Lens (view)
import Dom.HTMLDivElement (addClass, hasClass, removeClass)
import Effect (Effect)
import Effect.Console (log)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Model.FormRules (subtitlesPanelVisible)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLInputElement as HI

setReverseLoopHandler :: Effect Unit
setReverseLoopHandler = genericErrorsHandler $ do
  components <- loadComponents
  let reverseLoop = view _reverseLoop components
  reverseLoopEvL <- eventListener reverseLoopListener
  addEventListener E.change reverseLoopEvL false (toEventTarget (HI.toElement reverseLoop))

reverseLoopListener :: Event -> Effect Unit
reverseLoopListener _ = genericErrorsHandler do
  components <- loadComponents
  let
    reverseLoop = view _reverseLoop components
    uploadLocalFile = view _uploadLocalFile components
    -- The result panels are shown once the results area has been revealed.
    HtmlVisualElements { playbackPositionResultRow: resultsRow, subtitlesRow } = components.htmlVisualElements
  enabled <- HI.checked reverseLoop
  resultsHidden <- hasClass "d-none" resultsRow
  log "[ReverseLoopHandler] set the uploadLocalFile to true"
  HI.setChecked true uploadLocalFile
  if subtitlesPanelVisible (not resultsHidden) enabled then removeClass "d-none" subtitlesRow else addClass "d-none" subtitlesRow
