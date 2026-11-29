module Endpoints.Cancel where

import Prelude

import Effect.Aff (Aff)
import Endpoints.ResponseParser (validateResponse)
import Fetch (Response, fetch, Method(..))
import Main.Config (backendUrl)
import Yoga.JSON (writeJSON)

cancelEndpoint :: String
cancelEndpoint = backendUrl <> "cancel"

callCancel :: String -> Aff Response
callCancel filename = do
  response <-
    fetch cancelEndpoint
      { method: POST
      , body: writeJSON { filename }
      , headers: { "Content-Type": "application/json" }
      }
  validateResponse response
