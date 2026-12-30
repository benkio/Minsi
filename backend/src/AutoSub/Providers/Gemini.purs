-- | Gemini Transcribe (free tier) via the Interactions API, verbatim mode
-- | with word timestamps. Custom vocabulary cannot be combined with word
-- | timestamps, so there is no prompt.
module AutoSub.Providers.Gemini (geminiProvider) where

import Prelude

import AutoSub.Http (postJson)
import AutoSub.Parsers (parseGemini)
import AutoSub.Run (fromAff, liftParse, require)
import AutoSub.Types (AutoSubProviderImpl, ProviderError(..))
import Control.Monad.Except (throwError)
import Data.Maybe (Maybe)
import Data.String (take)
import Effect.Class (liftEffect)
import Node.Buffer (toString)
import Node.Encoding (Encoding(..))
import Node.FS.Aff (readFile)
import Yoga.JSON (writeJSON)

geminiUrl :: String
geminiUrl = "https://generativelanguage.googleapis.com/v1beta/interactions"

geminiModel :: String
geminiModel = "gemini-transcribe-1"

geminiTimeoutMs :: Int
geminiTimeoutMs = 120000

geminiRequestBody :: String -> String -> String
geminiRequestBody language audioBase64 = writeJSON
  { model: geminiModel
  , input: [ { "type": "audio", data: audioBase64, mime_type: "audio/mp3" } ]
  , generation_config:
      { transcription_config:
          { language_codes: [ language ]
          , mode: { "type": "verbatim", timestamp_granularities: [ "word" ] }
          }
      }
  }

geminiProvider :: Maybe String -> AutoSubProviderImpl
geminiProvider maybeKey =
  { transcribe: \clip -> do
      key <- require "MINSI_GEMINI_API_KEY is not set" maybeKey
      audio <- require "no audio for this clip" clip.audioPath
      encoded <- fromAff $ readFile audio >>= liftEffect <<< toString Base64
      reply <- fromAff $ postJson geminiUrl [ { name: "x-goog-api-key", value: key } ] (geminiRequestBody clip.language encoded) geminiTimeoutMs
      when (reply.status < 200 || reply.status >= 300) $
        throwError (ProviderFailed ("gemini HTTP " <> show reply.status <> ": " <> take 300 reply.body))
      liftParse (parseGemini reply.body)
  }
