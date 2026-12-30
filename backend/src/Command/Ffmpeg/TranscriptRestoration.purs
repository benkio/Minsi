module Command.Ffmpeg.TranscriptRestoration where

import Prelude

import Config (punctuationServiceUrl)
import Control.Alt ((<|>))
import Control.Monad.Error.Class (catchError, throwError)
import Data.Bifunctor (lmap)
import Data.Either (Either(..), either, note)
import Data.Maybe (Maybe(..), fromMaybe)
import Effect (Effect)
import Effect.Aff (Aff, makeAff, nonCanceler)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (error)
import Yoga.JSON (readJSON, writeJSON)

type HttpReply =
  { status :: Int
  , ok :: Boolean
  , statusText :: String
  , body :: String
  }

type RestorationPayload =
  { text :: Maybe String
  , error :: Maybe String
  , detail :: Maybe String
  }

-- | Reads the restoration service's reply: the restored text, or the service's
-- | own error message when the reply is not a success.
decodeReply :: HttpReply -> Either String String
decodeReply reply = do
  payload <- if reply.body == "" then Right emptyPayload else lmap (const invalidJson) (readJSON reply.body)
  when (not reply.ok) $ Left (failure (fromMaybe reply.statusText (payload.error <|> payload.detail)))
  note "[Transcription] Restoration service response missing `text`." payload.text
  where
  emptyPayload :: RestorationPayload
  emptyPayload = { text: Nothing, error: Nothing, detail: Nothing }
  invalidJson = "[Transcription] Restoration service returned invalid JSON (" <> show reply.status <> ")."
  failure details = "[Transcription] Restoration failed (" <> show reply.status <> "): " <> details

restoreTranscript :: String -> Aff String
restoreTranscript text = do
  serviceUrl <- liftEffect punctuationServiceUrl
  reply <- makeAff \done -> do
    _postJson serviceUrl (writeJSON { text })
      (\r -> done (Right r))
      (\err -> done (Left (error err)))
    pure nonCanceler
  either (throwError <<< error) pure (decodeReply reply)

restoreTranscriptWithFallback :: String -> Aff String
restoreTranscriptWithFallback text =
  if text == "" then pure text
  else
    catchError
      (restoreTranscript text)
      (\err -> liftEffect (log ("[Transcription] Restoration fallback due to: " <> show err)) *> pure text)

foreign import _postJson :: String -> String -> (HttpReply -> Effect Unit) -> (String -> Effect Unit) -> Effect Unit
