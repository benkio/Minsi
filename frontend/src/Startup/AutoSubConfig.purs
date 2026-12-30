-- | Loads the backend's automatic subtitle configuration once at startup so
-- | the UI can hide the draft control when the provider is off (#187).
module Startup.AutoSubConfig (loadAutoSubConfig) where

import Prelude

import Config (setAutoSubClientConfig)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Endpoints.Config (callConfig)
import Handlers.Inputs.ApplyAvailability (refreshApplyAvailability)
import Handlers.Inputs.AutoSubProviderHandler (syncAutoSubProviderSelect)

loadAutoSubConfig :: Aff Unit
loadAutoSubConfig = do
  config <- callConfig
  liftEffect do
    setAutoSubClientConfig config
    syncAutoSubProviderSelect
    refreshApplyAvailability
