module Command.Ffmpeg.LoopbackSpeed where

import Prelude

import Command.Command (runTrackedCommand)
import Command.Ffmpeg.Base (baseFlagsInput, baseFlagsOutput)
import Constants (mp4, tempVideo)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds)
import Effect.Aff (Aff, finally)
import Effect.Class (liftEffect)
import Effect.Console (log)
import InMemoryDB (Store)
import MinsiErrors (MinsiError(..))
import Node.FS.Sync as FSSync
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

loopbackSpeedTimeout :: Maybe Milliseconds
loopbackSpeedTimeout = Nothing

applyLoopbackSpeed :: Store -> FilePath -> Number -> Aff ExecaResult
applyLoopbackSpeed store filename loopbackSpeed = do
  finally (loopbackSpeedCleanup filename) (makeLoopbackSpeed store filename loopbackSpeed)

makeLoopbackSpeed :: Store -> FilePath -> Number -> Aff ExecaResult
makeLoopbackSpeed store filename loopbackSpeed = do
  args <- liftEffect $ loopbackSpeedArgs <$> mp4 filename <*> tempVideo filename <*> pure loopbackSpeed
  process <- runTrackedCommand store filename loopbackSpeedTimeout args FfmpegVideoError "ffmpeg"
  process.getResult

loopbackSpeedArgs :: FilePath -> FilePath -> Number -> Array String
loopbackSpeedArgs input output rawSpeed =
  baseFlagsInput <> [ "-i", input, "-vf", videoFilterArg, "-af", audioFilterArg ] <> codecFlags <> baseFlagsOutput <> [ output ]
  where
  speed = clampSpeed rawSpeed
  videoFilterArg = "setpts=PTS/" <> show speed
  audioFilterArg = buildAtempoArg speed <> ",loudnorm=I=-16:TP=-1.5:LRA=11:dual_mono=true"
  codecFlags =
    [ "-c:v"
    , "libx264"
    , "-c:a"
    , "aac"
    ]

clampSpeed :: Number -> Number
clampSpeed speed
  | speed < 0.25 = 0.25
  | speed > 4.0 = 4.0
  | otherwise = speed

buildAtempoArg :: Number -> String
buildAtempoArg speed
  | speed <= 0.5 = "atempo=0.5,atempo=" <> show (speed / 0.5)
  | speed <= 2.0 = "atempo=" <> show speed
  | otherwise = "atempo=2.0,atempo=" <> show (speed / 2.0)

loopbackSpeedCleanup :: String -> Aff Unit
loopbackSpeedCleanup filename = liftEffect do
  filepathMp4 <- mp4 filename
  filepathTempVideo <- tempVideo filename
  log $ "[LoopbackSpeed] delete source video: " <> show filepathMp4
  FSSync.rm filepathMp4
  log $ "[LoopbackSpeed] rename " <> show filepathTempVideo <> " into " <> show filepathMp4
  FSSync.rename filepathTempVideo filepathMp4
