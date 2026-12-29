module Endpoints.Config
  ( callConfig
  , parseConfigResponse
  ) where

import Prelude

import Config (backendUrl)
import Contracts.Api (ConfigResponse)
import Data.Either (Either(..), either)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Fetch (Method(..), fetch)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Yoga.JSON (readJSON)

configEndpoint :: String
configEndpoint = backendUrl <> "config"

-- | Reads the non-secret automatic subtitle configuration from the backend.
callConfig :: Aff ConfigResponse
callConfig = do
  response <- fetch configEndpoint { method: GET }
  body <- response.text
  if response.ok then
    either
      (\_ -> liftEffect $ throwMinsiError (ErrorResponse response.status body))
      pure
      (parseConfigResponse body)
  else
    liftEffect $ throwMinsiError (ErrorResponse response.status body)

parseConfigResponse :: String -> Either String ConfigResponse
parseConfigResponse body = case readJSON body of
  Left err -> Left (show err)
  Right r -> Right r
