-- | Mutable in-memory automatic subtitle provider choice (#187).
-- | Seeded from MINSI_AUTOSUB_PROVIDER (off by default) at startup and
-- | updated when the user picks a provider in the UI. Kept in a Ref so the
-- | active provider is shared by all requests on this service instance.
module AutoSubSettings where

import Prelude

import Config (AutoSubProvider, autoSubConfig)
import Data.Maybe (Maybe)
import Effect (Effect)
import Effect.Ref (Ref)
import Effect.Ref as Ref

type AutoSubSettings =
  { provider :: Ref AutoSubProvider
  , geminiApiKey :: Maybe String
  , maxSeconds :: Int
  }

-- | Reads the environment once and stores the initial provider choice.
initAutoSubSettings :: Effect AutoSubSettings
initAutoSubSettings = do
  { provider, geminiApiKey, maxSeconds } <- autoSubConfig
  providerRef <- Ref.new provider
  pure { provider: providerRef, geminiApiKey, maxSeconds }

getAutoSubProvider :: AutoSubSettings -> Effect AutoSubProvider
getAutoSubProvider settings = Ref.read settings.provider

setAutoSubProvider :: AutoSubSettings -> AutoSubProvider -> Effect Unit
setAutoSubProvider settings provider = Ref.write provider settings.provider
