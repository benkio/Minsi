module Endpoints.AutoSub (callAutoSubDraft) where

import Prelude

import Config (backendUrl)
import Contracts.Api (AutoSubDraftResponse)
import Effect.Aff (Aff)
import Endpoints.ResponseParser (decodeJsonResponse)
import Fetch (Method(..), fetch)
import Model.State.State (State)
import Yoga.JSON (writeJSON)

autoSubEndpoint :: String
autoSubEndpoint = backendUrl <> "autosub"

-- | Asks the service for a draft of subtitle rows for the clip (#189). The
-- | draft is for review only; it creates no job and changes nothing on the server.
callAutoSubDraft :: State -> Aff AutoSubDraftResponse
callAutoSubDraft state = do
  response <- fetch autoSubEndpoint
    { method: POST
    , body: writeJSON state
    , headers: { "Content-Type": "application/json" }
    }
  decodeJsonResponse "autosub" response
