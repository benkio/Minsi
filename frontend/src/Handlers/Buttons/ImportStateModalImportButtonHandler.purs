module Handlers.Buttons.ImportStateModalImportButtonHandler where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_importStateModalImportButton, _importStateModalTextarea)
import Components.HtmlIdAndClasses (importStateModalId)
import Components.Modal (hideModal)
import Data.Either (Either, either)
import Data.Lens (view)
import Dom.Window (confirmAction)
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.State.State (State)
import Model.State.StateToHtml (loadCurrentState)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLTextAreaElement as HTA
import Yoga.JSON (readJSON)

setImportStateModalImportButtonHandler :: Effect Unit
setImportStateModalImportButtonHandler = do
  components <- loadComponents
  let
    button = view _importStateModalImportButton components
    textarea = view _importStateModalTextarea components
  evL <- eventListener (importStateModalImportClick textarea)
  addEventListener E.click evL false (toEventTarget (HB.toElement button))

importStateModalImportClick :: HTA.HTMLTextAreaElement -> Event -> Effect Unit
importStateModalImportClick textarea _ =
  genericErrorsHandler do
    jsonText <- HTA.value textarea
    either (throwMinsiError <<< JSONParsingError <<< show) importState (readJSON jsonText :: Either _ State)

importState :: State -> Effect Unit
importState state = do
  confirmed <- confirmAction "Importing replaces the current form values. Continue?"
  when confirmed do
    loadCurrentState state
    hideModal importStateModalId
