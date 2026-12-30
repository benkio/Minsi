module MinsiErrors where

import Prelude

import Effect (Effect)
import Effect.Console (log)
import Effect.Exception (error, throwException)

data MinsiError
  = DependencyError String
  | UpdateError String
  | YtdlpError String
  | FfmpegVideoError String
  | FfmpegGifError String
  | FfmpegMp3Error String
  | TranscriptionError String
  | AutoSubError String
  | InvalidInputError String

instance Show MinsiError where
  show (YtdlpError s) = "🚫 Ytdlp error: " <> s
  show (FfmpegVideoError s) = "🚫 Ffmpeg video error: " <> s
  show (FfmpegMp3Error s) = "🚫 Ffmpeg mp3 error: " <> s
  show (FfmpegGifError s) = "🚫 Ffmpeg gif error: " <> s
  show (TranscriptionError s) = "🚫 Transcription error: " <> s
  show (AutoSubError s) = "🚫 Automatic subtitle error: " <> s
  show (DependencyError s) = "🚫 Error while checking dependencies: " <> s
  show (UpdateError s) = "🚫 Error while checking updates: " <> s
  show (InvalidInputError s) = "🚫 Error while checking updates: " <> s

throwMinsiError :: forall a. MinsiError -> Effect a
throwMinsiError e = do
  log message
  throwException (error message)
  where
  message = show e
