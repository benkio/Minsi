-- | Exposes the non-secret automatic subtitle configuration to the web UI so
-- | it can hide the draft control when the provider is off and explain the
-- | length cap (#187).
module Controller.ConfigController where

import Prelude

import Api.HttpLog (respondJsonGet)
import Config (AutoSubProvider(..), autoSubConfig)
import Contracts.Api (ConfigResponse)
import Effect.Class (liftEffect)
import Node.Express.Handler (Handler)

configController :: Handler
configController = do
  { provider, maxSeconds } <- liftEffect autoSubConfig
  let
    response :: ConfigResponse
    response =
      { autosubEnabled: provider /= AutoSubOff
      , autosubMaxSeconds: maxSeconds
      }
  respondJsonGet "/config" 200 response
