module Command.Ffmpeg.Mp3 where

import Prelude

import Command.Command (runCommand)
import Command.ExecaHelpers (discardOutputOnFailure)
import Command.Ffmpeg.Base (baseFlagsInput, baseFlagsOutput)
import Constants (mp3, mp4)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import MinsiErrors (MinsiError(..))
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

extractMp3Timeout :: Maybe Milliseconds
extractMp3Timeout = Just $ Milliseconds 5000.0

extractMp3 :: FilePath -> Aff ExecaResult
extractMp3 filename = do
  filepathMp3 <- liftEffect $ mp3 filename
  filepathMp4 <- liftEffect $ mp4 filename
  let args = extractMp3CommandArgs filepathMp3 filepathMp4
  discardOutputOnFailure filepathMp3 do
    process <- runCommand extractMp3Timeout args FfmpegMp3Error "ffmpeg"
    process.getResult

extractMp3CommandArgs :: FilePath -> FilePath -> Array String
extractMp3CommandArgs filepathMp3 filepathMp4 =
  baseFlagsInput <> [ "-i", filepathMp4, "-vn", "-acodec", "libmp3lame", "-y" ] <> baseFlagsOutput <> [ filepathMp3 ]
