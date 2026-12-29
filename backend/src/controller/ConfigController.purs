-- | Exposes the non-secret automatic subtitle configuration to the web UI so
-- | it can show the active provider (and hide draft controls when off) and
-- | explain the length cap (#187).
module Controller.ConfigController where

import Prelude

import Api.HttpLog (respondJsonGet)
import AutoSubSettings (AutoSubSettings, getAutoSubProvider)
import Config (AutoSubProvider(..))
import Contracts.Api (ConfigResponse)
import Effect.Class (liftEffect)
import Node.Express.Handler (Handler)

configController :: AutoSubSettings -> Handler
configController settings = do
  provider <- liftEffect $ getAutoSubProvider settings
  respondJsonGet "/config" 200 (configResponse provider settings.maxSeconds)

configResponse :: AutoSubProvider -> Int -> ConfigResponse
configResponse provider maxSeconds =
  { autosubProvider: show provider
  , autosubEnabled: provider /= AutoSubOff
  , autosubMaxSeconds: maxSeconds
  }
