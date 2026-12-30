-- | whisper.cpp on this machine: word-level segments with token
-- | probabilities (the only provider that reports confidence).
module AutoSub.Providers.Local (localProvider) where

import Prelude

import AutoSub.Parsers (parseWhisperCpp)
import AutoSub.Run (AutoSubM, fromAff, liftParse, require, runStep, withTempDir)
import AutoSub.Types (AutoSubProviderImpl)
import Command.Ffmpeg.WhisperAudio (convertToWhisperWav)
import Command.Whisper (whisperTranscribe)
import Data.Maybe (fromMaybe)
import Effect.Class (liftEffect)
import Node.Encoding (Encoding(..))
import Node.FS.Aff (readTextFile)
import Node.Path as Path
import Node.Process (lookupEnv)

localProvider :: AutoSubProviderImpl
localProvider =
  { precheck: \_ -> void whisperModel
  , transcribe: \clip -> do
      model <- whisperModel
      binary <- liftEffect $ fromMaybe "whisper-cli" <$> lookupEnv "MINSI_WHISPER_BIN"
      audio <- require "no audio for this clip" clip.audioPath
      json <- withTempDir \dir -> do
        let
          wav = Path.concat [ dir, "a.wav" ]
          outputPrefix = Path.concat [ dir, "out" ]
        runStep "ffmpeg" (convertToWhisperWav audio wav)
        runStep binary (whisperTranscribe { binary, model, wav, language: clip.language, outputPrefix })
        fromAff $ readTextFile UTF8 (outputPrefix <> ".json")
      liftParse (parseWhisperCpp json)
  }

whisperModel :: AutoSubM String
whisperModel = liftEffect (lookupEnv "MINSI_WHISPER_MODEL") >>= require "MINSI_WHISPER_MODEL (a ggml model file) is not set"
