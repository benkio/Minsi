-- | The single AutoSubProvider interface (#188). Every implementation (ytdlp,
-- | gemini, local) returns timed words on the clip's own timeline; the shared
-- | row grouping then turns them into draft rows. Failures are contained:
-- | they are returned as a 'ProviderError', never thrown into a pipeline.
module AutoSub.Provider
  ( AutoSubProviderImpl
  , providerFor
  , transcribeRows
  , geminiProvider
  , localProvider
  , ytdlpProvider
  ) where

import Prelude

import AutoSub.Parsers (parseGemini, parseJson3, parseWhisperCpp)
import AutoSub.RowGrouping (groupRows)
import AutoSub.Types (ClipInput, DraftRow, ProviderError(..), TimedWord)
import Command.Ytdlp (ytdlpBinaryPath)
import Config (AutoSubProvider(..))
import Control.Monad.Error.Class (try)
import Data.Array as Array
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), fromMaybe)
import Data.String (Pattern(..), stripPrefix)
import Effect (Effect)
import Effect.Aff (Aff, makeAff, nonCanceler)
import Effect.Class (liftEffect)
import Effect.Exception (message)
import Node.Process (lookupEnv)
import Yoga.JSON (writeJSON)

-- | A provider turns a clip into timed words.
type AutoSubProviderImpl =
  { transcribe :: ClipInput -> Aff (Either ProviderError (Array TimedWord))
  }

-- | The implementation for a configured provider; Nothing when off.
providerFor :: { geminiApiKey :: Maybe String } -> AutoSubProvider -> Maybe AutoSubProviderImpl
providerFor settings = case _ of
  AutoSubOff -> Nothing
  AutoSubYtdlp -> Just ytdlpProvider
  AutoSubGemini -> Just (geminiProvider settings.geminiApiKey)
  AutoSubLocal -> Just localProvider

-- | Transcribes and groups into rows. A provider that returns no words is a
-- | failure, so an empty draft is never presented as success.
transcribeRows :: AutoSubProviderImpl -> ClipInput -> Aff (Either ProviderError (Array DraftRow))
transcribeRows impl clip = do
  result <- impl.transcribe clip
  pure case result of
    Right words | Array.null words -> Left (ProviderFailed "no words were returned")
    Right words -> Right (groupRows words)
    Left e -> Left e

providerTimeout :: Int
providerTimeout = 120000

geminiUrl :: String
geminiUrl = "https://generativelanguage.googleapis.com/v1beta/interactions"

geminiModel :: String
geminiModel = "gemini-transcribe-1"

geminiProvider :: Maybe String -> AutoSubProviderImpl
geminiProvider maybeKey = { transcribe }
  where
  transcribe clip = case maybeKey, clip.audioPath of
    Nothing, _ -> pure $ Left (ProviderUnavailable "MINSI_GEMINI_API_KEY is not set")
    _, Nothing -> pure $ Left (ProviderUnavailable "no audio for this clip")
    Just key, Just audio -> do
      encoded <- readBase64 audio
      case encoded of
        Left e -> pure $ Left e
        Right data64 ->
          let
            body = writeJSON
              { model: geminiModel
              , input: [ { "type": "audio", data: data64, mime_type: "audio/mp3" } ]
              , generation_config:
                  { transcription_config:
                      { language_codes: [ clip.language ]
                      , mode: { "type": "verbatim", timestamp_granularities: [ "word" ] }
                      }
                  }
              }
          in
            runIo (_postGemini geminiUrl key body providerTimeout) >>= pure <<< (_ >>= fromParse <<< parseGemini)

localProvider :: AutoSubProviderImpl
localProvider = { transcribe }
  where
  transcribe clip = do
    model <- liftEffect $ lookupEnv "MINSI_WHISPER_MODEL"
    binary <- liftEffect $ fromMaybe "whisper-cli" <$> lookupEnv "MINSI_WHISPER_BIN"
    case model, clip.audioPath of
      Nothing, _ -> pure $ Left (ProviderUnavailable "MINSI_WHISPER_MODEL (a ggml model file) is not set")
      _, Nothing -> pure $ Left (ProviderUnavailable "no audio for this clip")
      Just m, Just audio ->
        runIo (_whisper "ffmpeg" binary m audio clip.language providerTimeout)
          >>= pure <<< (_ >>= fromParse <<< parseWhisperCpp)

ytdlpProvider :: AutoSubProviderImpl
ytdlpProvider = { transcribe }
  where
  transcribe clip = case clip.sourceUrl of
    Nothing -> pure $ Left (ProviderUnavailable "no known source URL for this clip")
    Just url -> do
      binary <- liftEffect ytdlpBinaryPath
      runIo (_captions binary url clip.language providerTimeout)
        >>= pure <<< (_ >>= fromParse <<< parseJson3 clip.startMs (clip.endMs - clip.startMs))

fromParse :: forall a. Either String a -> Either ProviderError a
fromParse = case _ of
  Left e -> Left (ProviderFailed e)
  Right a -> Right a

-- | Runs a callback-style FFI call, mapping its error text to a ProviderError.
runIo :: ((String -> Effect Unit) -> (String -> Effect Unit) -> Effect Unit) -> Aff (Either ProviderError String)
runIo call = do
  r <- try $ makeAff \done -> do
    call (done <<< Right <<< Right) (done <<< Right <<< Left)
    pure nonCanceler
  pure case r of
    Left e -> Left (ProviderFailed (message e))
    Right (Right out) -> Right out
    Right (Left msg) -> Left case stripPrefix (Pattern "UNAVAILABLE:") msg of
      Just why -> ProviderUnavailable why
      Nothing -> ProviderFailed msg

readBase64 :: String -> Aff (Either ProviderError String)
readBase64 path = do
  r <- try $ liftEffect (_readBase64 path)
  pure case r of
    Left e -> Left (ProviderFailed ("cannot read the clip audio: " <> message e))
    Right s -> Right s

foreign import _postGemini :: String -> String -> String -> Int -> (String -> Effect Unit) -> (String -> Effect Unit) -> Effect Unit
foreign import _whisper :: String -> String -> String -> String -> String -> Int -> (String -> Effect Unit) -> (String -> Effect Unit) -> Effect Unit
foreign import _captions :: String -> String -> String -> Int -> (String -> Effect Unit) -> (String -> Effect Unit) -> Effect Unit
foreign import _readBase64 :: String -> Effect String
