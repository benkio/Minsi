module Config where

import Data.Int (fromString)
import Data.Maybe (Maybe(..), fromMaybe, isJust)
import Data.String (toLower, trim)
import Effect (Effect)
import Effect.Console (log)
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
parsePort raw = fromMaybe defaultPort (raw >>= fromString >>= validPort)
  where
  validPort p = if p >= 1 && p <= 65535 then Just p else Nothing

-- | HTTP port, overridable with the MINSI_PORT environment variable.
serverPort :: Effect Int
serverPort = parsePort <$> lookupEnv "MINSI_PORT"

-- | Automatic draft subtitle providers. Only free providers are offered;
-- | 'AutoSubOff' is the default and disables the feature completely.
data AutoSubProvider
  = AutoSubOff
  | AutoSubYtdlp
  | AutoSubGemini
  | AutoSubLocal

derive instance Eq AutoSubProvider

instance Show AutoSubProvider where
  show = case _ of
    AutoSubOff -> "off"
    AutoSubYtdlp -> "ytdlp"
    AutoSubGemini -> "gemini"
    AutoSubLocal -> "local"

type AutoSubConfig =
  { provider :: AutoSubProvider
  , geminiApiKey :: Maybe String
  , maxSeconds :: Int
  }

-- | Longest clip a draft is generated for, in seconds (owner decision in #185).
defaultAutoSubMaxSeconds :: Int
defaultAutoSubMaxSeconds = 25

-- | Strict parse of a provider name for runtime selection: Nothing for
-- | anything other than off, ytdlp, gemini or local (case-insensitive).
parseAutoSubProviderInput :: String -> Maybe AutoSubProvider
parseAutoSubProviderInput raw = case toLower <<< trim $ raw of
  "off" -> Just AutoSubOff
  "ytdlp" -> Just AutoSubYtdlp
  "gemini" -> Just AutoSubGemini
  "local" -> Just AutoSubLocal
  _ -> Nothing

-- | MINSI_AUTOSUB_PROVIDER: off (default), ytdlp, gemini or local.
-- | Absent or unrecognised values leave auto subtitles off.
parseAutoSubProvider :: Maybe String -> AutoSubProvider
parseAutoSubProvider raw = fromMaybe AutoSubOff (raw >>= parseAutoSubProviderInput)

-- | MINSI_AUTOSUB_MAX_SECONDS: positive integer, default 25.
parseAutoSubMaxSeconds :: Maybe String -> Int
parseAutoSubMaxSeconds raw = fromMaybe defaultAutoSubMaxSeconds (raw >>= fromString >>= positive)
  where
  positive s = if s > 0 then Just s else Nothing

-- | MINSI_GEMINI_API_KEY: absent or blank means no key.
parseGeminiApiKey :: Maybe String -> Maybe String
parseGeminiApiKey raw = trim <$> raw >>= \key -> if key /= "" then Just key else Nothing

-- | Runtime automatic subtitle settings, read from the environment.
autoSubConfig :: Effect AutoSubConfig
autoSubConfig = do
  rawProvider <- lookupEnv "MINSI_AUTOSUB_PROVIDER"
  let
    provider = parseAutoSubProvider rawProvider
    normalized = toLower <<< trim <$> rawProvider
  when (isJust rawProvider && provider == AutoSubOff && normalized /= Just "off")
    $ log
    $ "[Config] Unknown MINSI_AUTOSUB_PROVIDER=" <> show rawProvider <> "; auto subtitles are off"
  apiKey <- parseGeminiApiKey <$> lookupEnv "MINSI_GEMINI_API_KEY"
  maxSeconds <- parseAutoSubMaxSeconds <$> lookupEnv "MINSI_AUTOSUB_MAX_SECONDS"
  pure
    { provider
    , geminiApiKey: apiKey
    , maxSeconds
    }
