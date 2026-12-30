-- | ffmpeg call that prepares a clip's audio for whisper.cpp (16 kHz mono wav).
module Command.Ffmpeg.WhisperAudio where

import Prelude

import Command.Command (runCommand)
import Command.Ffmpeg.Base (baseFlagsInput)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import MinsiErrors (MinsiError(..))
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

convertToWhisperWavTimeout :: Maybe Milliseconds
convertToWhisperWavTimeout = Just $ Milliseconds 60000.0

convertToWhisperWav :: FilePath -> FilePath -> Aff ExecaResult
convertToWhisperWav audio wav = do
  process <- runCommand convertToWhisperWavTimeout (convertToWhisperWavArgs audio wav) AutoSubError "ffmpeg"
  process.getResult

convertToWhisperWavArgs :: FilePath -> FilePath -> Array String
convertToWhisperWavArgs audio wav =
  baseFlagsInput <> [ "-i", audio, "-ar", "16000", "-ac", "1", "-y", wav ]
