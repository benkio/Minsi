module Handlers.Buttons.DownloadAllButtonHandler where

import Data.Either (either)
import Data.Foldable (for_)
import Data.Tuple (fst)
import Effect (Effect)
import Effect.Aff (Aff, attempt, runAff_)
import Effect.Class (liftEffect)
import Endpoints.Download (triggerDownloadLink)
import Endpoints.Output (allOutputKinds, checkOutputExists, outputKindFileType)
import Components.HtmlComponents (loadComponents)
import Components.HtmlComponents.Lenses (_downloadAllButton)
import Components.HtmlIdAndClasses (downloadAllButtonId)
import Data.Lens (view)
import Handlers.Global.ErrorHandlers (genericErrorHandlerLogic, genericErrorsHandler, genericErrorsHandlerEither)
import Model.State.Lenses (_filename)
import Model.State.ValidatedState (getValidatedState)
import Prelude
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.Event.Internal.Types (Event)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLButtonElement as HB

setDownloadAllButtonHandler :: Effect Unit
setDownloadAllButtonHandler = genericErrorsHandler $ do
  components <- loadComponents
  let downloadAllButton = view _downloadAllButton components
  evL <- eventListener downloadAllButtonEventListener
  addEventListener E.click evL false (toEventTarget (HB.toElement downloadAllButton))

downloadAllButtonEventListener :: Event -> Effect Unit
downloadAllButtonEventListener _ = genericErrorsHandler $ do
  stateComponents <- getValidatedState downloadAllButtonId
  let filename = view _filename (fst stateComponents)
  runAff_ genericErrorsHandlerEither (downloadAll filename)

-- | Checks each output with the service before starting its download. A
-- | missing output is reported (standard error) without stopping the others.
downloadAll :: String -> Aff Unit
downloadAll filename = for_ allOutputKinds \kind -> do
  outcome <- attempt (checkOutputExists filename kind *> liftEffect (triggerDownloadLink filename (outputKindFileType kind)))
  either genericErrorHandlerLogic pure outcome
