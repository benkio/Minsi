module Endpoints.Transcript
  ( transcriptEndpoint
  , callTranscript
  , isTranscriptRejection
  ) where

import Prelude

import Contracts.Api (TranscriptResponse)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Endpoints.ResponseParser (decodeJsonResponse, errorTextFromBody)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Fetch (Method(..), fetch)
import Config (backendUrl)
import Yoga.JSON (writeJSON)

transcriptEndpoint :: String
transcriptEndpoint = backendUrl <> "transcript"

callTranscript :: String -> Aff TranscriptResponse
callTranscript filename = do
  response <- fetch transcriptEndpoint
    { method: POST
    , body: writeJSON { filename }
    , headers: { "Content-Type": "application/json" }
    }
  if isTranscriptRejection response.status then
    response.text >>= \body -> liftEffect $ throwMinsiError (TranscriptUnavailable (errorTextFromBody body))
  else decodeJsonResponse "transcript" response

-- | The service answers 400 for an invalid output name and 404 when no
-- | transcript exists; both mean the transcript is unavailable (standard error).
isTranscriptRejection :: Int -> Boolean
isTranscriptRejection status = status == 400 || status == 404
