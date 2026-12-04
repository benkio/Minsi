module Handlers.Buttons.ImportStateButtonHandler where

import Prelude

import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_importStateButton, _importStateModalTextarea)
import Components.HtmlIdAndClasses (importStateModalFileId, importStateModalId)
import Components.Modal (showModal)
import Data.Lens (view)
import Data.Foldable (traverse_)
import Data.Maybe (Maybe(..))
import Dom.Events (dispatchBubbling)
import Dom.Window (getDocument)
import Web.DOM.Element (toEventTarget)
import Web.DOM.NonElementParentNode (getElementById)
import Web.HTML.HTMLInputElement as HI
import Effect (Effect)
import Handlers.Global.ErrorHandlers (genericErrorsHandler)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLTextAreaElement as HTA

setImportStateButtonHandler :: Effect Unit
setImportStateButtonHandler = do
  components <- loadComponents
  let importStateButton = view _importStateButton components
  evL <- eventListener importStateButtonEventListener
  addEventListener E.click evL false (toEventTarget (HB.toElement importStateButton))

importStateButtonEventListener :: Event -> Effect Unit
importStateButtonEventListener _ =
  genericErrorsHandler do
    components <- loadComponents
    let textarea = view _importStateModalTextarea components
    HTA.setValue "" textarea
    -- start from an empty picker too, so choosing the same file again still fires a change
    doc <- getDocument
    getElementById importStateModalFileId doc >>= traverse_ \el -> do
      traverse_ (HI.setValue "") (HI.fromElement el)
      -- the change this fires also drops any file read still in flight
      dispatchBubbling "change" (toEventTarget el)
    showModal importStateModalId Nothing
