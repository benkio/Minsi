module Endpoints.AutoSubProvider (callSelectAutoSubProvider) where

import Prelude

import Config (backendUrl)
import Contracts.Api (ConfigResponse)
import Effect.Aff (Aff)
import Endpoints.ResponseParser (decodeJsonResponse)
import Fetch (Method(..), fetch)
import Yoga.JSON (writeJSON)

autoSubProviderEndpoint :: String
autoSubProviderEndpoint = backendUrl <> "autosubProvider"

-- | Asks the backend to switch the automatic subtitle provider (#187) and
-- | returns the updated non-secret configuration.
callSelectAutoSubProvider :: String -> Aff ConfigResponse
callSelectAutoSubProvider provider = do
  response <- fetch autoSubProviderEndpoint
    { method: POST
    , body: writeJSON { autosubProvider: provider }
    , headers: { "Content-Type": "application/json" }
    }
  decodeJsonResponse "autosubProvider" response
