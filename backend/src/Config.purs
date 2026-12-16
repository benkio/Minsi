module Config where

import Data.Int (fromString)
import Data.Maybe (Maybe(..), fromMaybe)
import Effect (Effect)
import Node.Process (lookupEnv)
import Prelude

-- | Must match the GitHub release tag format (e.g. "v1.2.3").
currentVersion :: String
currentVersion = "5.1"

punctuationServiceUrl :: Effect String
punctuationServiceUrl = fromMaybe "http://127.0.0.1:8090/restore" <$> lookupEnv "MINSI_PUNCTUATION_SERVICE_URL"

defaultPort :: Int
defaultPort = 8876

-- | Parses a port value; falls back to 'defaultPort' when absent, malformed or out of range.
parsePort :: Maybe String -> Int
parsePort raw = case raw >>= fromString of
  Just p | p >= 1 && p <= 65535 -> p
  _ -> defaultPort

-- | HTTP port, overridable with the MINSI_PORT environment variable.
serverPort :: Effect Int
serverPort = parsePort <$> lookupEnv "MINSI_PORT"
