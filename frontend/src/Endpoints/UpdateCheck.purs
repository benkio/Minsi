module Endpoints.UpdateCheck where

import Prelude

import Contracts.Api (UpdateCheckResponse)
import Effect.Aff (Aff)
import Endpoints.ResponseParser (decodeJsonResponse)
import Fetch (Method(..), fetch)
import Config (backendUrl)

updateCheckEndpoint :: String
updateCheckEndpoint = backendUrl <> "updateCheck"

callUpdateCheck :: Aff UpdateCheckResponse
callUpdateCheck = do
  response <- fetch updateCheckEndpoint { method: POST }
  decodeJsonResponse "updateCheck" response
