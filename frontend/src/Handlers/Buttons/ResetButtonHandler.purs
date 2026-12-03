module Handlers.Buttons.ResetButtonHandler where

import Prelude

import Dom.Window (confirmAction)
import Effect (Effect)
import Effect.Aff (runAff_)
import Endpoints.Reset (callReset)
import Components.HtmlComponents (HtmlInputs(..), loadComponents, localFileInputSourceValue)
import Components.HtmlComponents.Lenses (_resetButton)
import Components.Toast (showSuccessToast)
import Data.Lens (view)
import Data.Maybe (isJust)
import Effect.Class (liftEffect)
import Effect.Exception (try)
import Model.FormRules (needsUploadAfterReset)
import Web.File.FileList (item)
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB

setResetButtonHandler :: Effect Unit
setResetButtonHandler = genericErrorsHandler $ do
  components <- loadComponents
  let resetButton = view _resetButton components
  resetButtonEventL <- eventListener resetButtonEventListener
  addEventListener E.click resetButtonEventL false (toEventTarget (HB.toElement resetButton))

resetButtonEventListener :: Event -> Effect Unit
resetButtonEventListener _ = do
  confirmed <- confirmAction "Reset clears all in-memory jobs and status. Continue?"
  when confirmed $ runAff_ genericErrorsHandlerEither (callReset *> liftEffect onResetConfirmed)

-- | The service confirmed the reset: tell the user, and mark a still selected local file for
-- | upload again, because the reset deleted the uploaded copy on the service.
onResetConfirmed :: Effect Unit
onResetConfirmed = do
  components <- loadComponents
  let HtmlInputs { inputSource, localFile, uploadLocalFile } = components.htmlInputs
  source <- HS.value inputSource
  files <- HI.files localFile
  let fileChosen = isJust (files >>= item 0)
  when (needsUploadAfterReset (source == localFileInputSourceValue) fileChosen) $
    HI.setChecked true uploadLocalFile
  -- The reset itself succeeded: a failing toast must not be reported as a reset error.
  void (try (showSuccessToast "Reset completed"))
