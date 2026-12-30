-- | whisper.cpp (`whisper-cli`): word-level transcription of a 16 kHz wav.
module Command.Whisper where

import Prelude

import Command.Command (runCommand)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import MinsiErrors (MinsiError(..))
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

type WhisperInput =
  { binary :: String
  , model :: FilePath
  , wav :: FilePath
  , language :: String
  , outputPrefix :: FilePath -- ^ whisper writes `<outputPrefix>.json`
  }

whisperTimeout :: Maybe Milliseconds
whisperTimeout = Just $ Milliseconds 120000.0

whisperTranscribe :: WhisperInput -> Aff ExecaResult
whisperTranscribe input = do
  process <- runCommand whisperTimeout (whisperArgs input) AutoSubError input.binary
  process.getResult

-- | One word per segment (`-ml 1 -sow`), full JSON with token probabilities.
whisperArgs :: WhisperInput -> Array String
whisperArgs { model, wav, language, outputPrefix } =
  [ "-m", model, "-f", wav, "-l", language, "-ojf", "-ml", "1", "-sow", "-of", outputPrefix ]
