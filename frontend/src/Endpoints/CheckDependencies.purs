module Endpoints.CheckDependencies
  ( callCheckDependencies
  , parseMissingDependencies
  ) where

import Prelude

import Config (backendUrl)
import Contracts.Api (CheckDependenciesResponse)
import Data.Either (Either(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Fetch (Method(..), fetch)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Yoga.JSON (readJSON)

checkDependeciesEndpoint :: String
checkDependeciesEndpoint = backendUrl <> "checkDependencies"

-- | The service answers 200 when everything is present and 500 with the list
-- | of missing tools otherwise; the list is read from that body directly.
callCheckDependencies :: Aff CheckDependenciesResponse
callCheckDependencies = do
  response <- fetch checkDependeciesEndpoint { method: POST }
  if response.ok then
    pure { missedDependencies: [] }
  else do
    body <- response.text
    case parseMissingDependencies body of
      Right missing -> pure missing
      Left _ -> liftEffect $ throwMinsiError (ErrorResponse response.status body)

parseMissingDependencies :: String -> Either String CheckDependenciesResponse
parseMissingDependencies body = case readJSON body of
  Left err -> Left (show err)
  Right r -> Right r
