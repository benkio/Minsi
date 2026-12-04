module Handlers.Buttons.ExportStateButtonHandler where

import Prelude

import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_clipboardOutputModalContent, _exportStateButton)
import Components.HtmlIdAndClasses (clipboardOutputModalId, downloadFilenameAttribute, exportStateButtonId)
import Components.Modal (showModal)
import Data.Lens (view)
import Data.Maybe (Maybe(..))
import Data.Tuple (fst, snd)
import Effect (Effect)
import Model.State.ValidatedState (getValidatedState)
import Web.DOM.Element (setAttribute, toEventTarget)
import Web.DOM.Node (setTextContent)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLPreElement as HP
import Yoga.JSON (writeJSON)

setExportStateButtonHandler :: Effect Unit
setExportStateButtonHandler = do
  components <- loadComponents
  let exportStateButton = view _exportStateButton components
  evL <- eventListener exportStateButtonEventListener
  addEventListener E.click evL false (toEventTarget (HB.toElement exportStateButton))

exportStateButtonEventListener :: Event -> Effect Unit
exportStateButtonEventListener _ = genericErrorsHandler $ do
  stateTuple <- getValidatedState exportStateButtonId
  let
    stateJson = writeJSON (fst stateTuple)
    clipboardContentEl = view _clipboardOutputModalContent (snd stateTuple)
  setTextContent stateJson (HP.toNode clipboardContentEl)
  setAttribute downloadFilenameAttribute "minsi-state.json" (HP.toElement clipboardContentEl)
  showModal clipboardOutputModalId (Just 5000)
