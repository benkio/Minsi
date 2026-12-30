module Handlers.Inputs.AutoSubProviderHandler (setAutoSubProviderHandler, syncAutoSubProviderSelect) where

import Prelude

import Components.HtmlComponents (loadAutoSubProviderSelect)
import Config (getAutoSubClientConfig, setAutoSubClientConfig)
import Data.Either (Either(..), either)
import Effect (Effect)
import Effect.Aff (launchAff_, try)
import Effect.Class (liftEffect)
import Endpoints.AutoSubProvider (callSelectAutoSubProvider)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import Web.DOM.Element (toEventTarget)
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.HTML.Event.EventTypes as E
import Web.HTML.HTMLSelectElement as HS

-- | Shows the provider currently active on the backend (loaded at startup).
syncAutoSubProviderSelect :: Effect Unit
syncAutoSubProviderSelect = genericErrorsHandler do
  select <- loadAutoSubProviderSelect
  config <- getAutoSubClientConfig
  HS.setValue config.autosubProvider select

-- | Posts the chosen provider to the backend on change and stores the answer.
-- | On failure the selector is reset to the last known provider.
setAutoSubProviderHandler :: Effect Unit
setAutoSubProviderHandler = genericErrorsHandler do
  select <- loadAutoSubProviderSelect
  listener <- eventListener \_ -> genericErrorsHandler do
    chosen <- HS.value select
    launchAff_ do
      result <- try (callSelectAutoSubProvider chosen)
      either
        ( \err -> do
            genericErrorsHandlerEither (Left err :: Either _ Unit)
            liftEffect syncAutoSubProviderSelect
        )
        (\config -> liftEffect (setAutoSubClientConfig config *> refreshApplyAvailability))
        result
  addEventListener E.change listener false (toEventTarget (HS.toElement select))
