-- | Gemini Transcribe (free tier) via the Interactions API, verbatim mode
-- | with word timestamps. Custom vocabulary cannot be combined with word
-- | timestamps, so there is no prompt.
module AutoSub.Providers.Gemini (geminiProvider) where

import Prelude

import AutoSub.Parsers (parseGemini)
import AutoSub.Run (fromAff, liftParse, require)
import AutoSub.Types (AutoSubProviderImpl, ProviderError(..))
import Control.Monad.Except (throwError)
import Data.Maybe (Maybe)
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff, finally, forkAff, joinFiber, killFiber, delay)
import Effect.Exception (error)
import Fetch (Method(..), fetch)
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

geminiTimeout :: Milliseconds
geminiTimeout = Milliseconds 120000.0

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
  { precheck: \_ -> void requireKey
  , transcribe: \clip -> do
      key <- requireKey
      audio <- require "no audio for this clip" clip.audioPath
      encoded <- fromAff $ readFile audio >>= liftEffect <<< toString Base64
      reply <- fromAff $ withTimeout geminiTimeout (post key (geminiRequestBody clip.language encoded))
      when (reply.status < 200 || reply.status >= 300) $
        throwError (ProviderFailed ("gemini HTTP " <> show reply.status <> ": " <> take 300 reply.body))
      liftParse (parseGemini reply.body)
  }
  where
  requireKey = require "MINSI_GEMINI_API_KEY is not set" maybeKey

post :: String -> String -> Aff { status :: Int, body :: String }
post key body = do
  response <- fetch geminiUrl
    { method: POST
    , headers: { "Content-Type": "application/json", "x-goog-api-key": key }
    , body
    }
  text <- response.text
  pure { status: response.status, body: text }

-- | Fails the action when it runs longer than the limit (cancelling a fetch
-- | aborts the request).
withTimeout :: forall a. Milliseconds -> Aff a -> Aff a
withTimeout limit action = do
  fiber <- forkAff action
  timer <- forkAff (delay limit *> killFiber (error "timed out") fiber)
  finally (killFiber (error "finished") timer) (joinFiber fiber)
