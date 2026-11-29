module Handlers.CancelButtonHandler where

import Prelude

import Components.HTMLTitle (setNormalTitle)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_loadingModalCancelButton, _pageTitle)
import Components.HtmlIdAndClasses (loadingModalId)
import Components.Modal (hideModal)
import Data.Lens (view)
import Data.Tuple (fst)
import Effect (Effect)
import Effect.Aff (runAff_)
import Endpoints.Cancel (callCancel)
import Handlers.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import Model.State.State (State(..))
import Model.State.StateFromHtml (getCurrentState)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB

setCancelButtonHandler :: Effect Unit
setCancelButtonHandler = genericErrorsHandler do
  components <- loadComponents
  let cancelButton = view _loadingModalCancelButton components
  cancelButtonEvL <- eventListener cancelButtonEventListener
  addEventListener E.click cancelButtonEvL false (toEventTarget (HB.toElement cancelButton))

cancelButtonEventListener :: Event -> Effect Unit
cancelButtonEventListener _ = genericErrorsHandler do
  state <- fst <$> getCurrentState
  components <- loadComponents
  let
    filename = case state of State rec -> rec.filename
    pageTitle = view _pageTitle components
  -- Close the blocking modal as soon as cancellation is requested; the
  -- polling loop stops on its own once the server reports Cancelled.
  hideModal loadingModalId
  setNormalTitle pageTitle
  runAff_ genericErrorsHandlerEither (void $ callCancel filename)
