module Command.Ffmpeg.Loop where

import Prelude

import Command.Command (runCommand)
import Command.ExecaHelpers (inPlaceStage)
import Command.Ffmpeg.Base (baseFlagsInput, baseFlagsOutput)
import Constants (mp4, reversed, reversedFull, tempVideo, txt)
import Data.Foldable (intercalate, traverse_)
import Data.Traversable (sequence)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import MinsiErrors (MinsiError(..))
import Node.Buffer (fromString)
import Node.Encoding (Encoding(..))
import Node.FS.Sync as FSSync
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

loopTimeout :: Maybe Milliseconds
loopTimeout = Nothing

applyReverseLoop :: FilePath -> Aff ExecaResult
applyReverseLoop filename = do
  inPlaceStage (loopCleanup filename) (loopDiscard filename) do
    _ <- makeReverseVideo filename
    makeConcatVideo filename

makeReverseVideo :: FilePath -> Aff ExecaResult
makeReverseVideo filename = do
  args <- liftEffect $ reverseLoopReverseArgs <$> mp4 filename <*> reversed filename
  process <- runCommand loopTimeout args FfmpegVideoError "ffmpeg"
  process.getResult

reverseLoopReverseArgs :: FilePath -> FilePath -> Array String
reverseLoopReverseArgs input output =
  baseFlagsInput
    <>
      [ "-i"
      , input
      , "-vf"
      , "reverse"
      , "-af"
      , "areverse"
      ]
    <> codecFlags
    <> baseFlagsOutput
    <> [ output ]
  where
  codecFlags =
    [ "-c:v"
    , "libx264"
    , "-c:a"
    , "aac"
    ]

makeConcatVideo :: FilePath -> Aff ExecaResult
makeConcatVideo filename = do
  args <- liftEffect $ prepareConcatArgs filename
  process <- runCommand loopTimeout args FfmpegVideoError "ffmpeg"
  process.getResult

prepareConcatArgs :: FilePath -> Effect (Array String)
prepareConcatArgs filename = do
  filepathMp4 <- mp4 filename
  filepathReversed <- reversed filename
  filepathTxt <- txt filename
  filepathReversedFull <- reversedFull filename
  writeConcatTxt filepathTxt [ filepathMp4, filepathReversed ]
  pure $ reverseLoopConcatArgs filepathTxt filepathReversedFull

reverseLoopConcatArgs :: FilePath -> FilePath -> Array String
reverseLoopConcatArgs filepathTxt output =
  baseFlagsInput
    <>
      [ "-f"
      , "concat"
      , "-safe"
      , "0"
      , "-i"
      , filepathTxt
      , "-c"
      , "copy"
      ]
    <> baseFlagsOutput
    <> [ output ]

writeConcatTxt :: FilePath -> Array FilePath -> Effect Unit
writeConcatTxt filepathTxt files = do
  bufferContent <- fromString content UTF8
  log $ "[Loop] write concat txt: " <> filepathTxt <> " content=" <> content
  FSSync.writeFile filepathTxt bufferContent

  where
  content = concatListContent files

concatListContent :: Array FilePath -> String
concatListContent files =
  intercalate "\n" (files <#> \f -> "file '" <> f <> "'")

loopCleanup :: String -> Effect Unit
loopCleanup filename = do
  filepathMp4 <- mp4 filename
  filepathTempVideo <- tempVideo filename
  filepathReversed <- reversed filename
  filepathTxt <- txt filename
  filepathReversedFull <- reversedFull filename
  mp4Exists <- FSSync.exists filepathMp4
  when mp4Exists do
    log $ "[Loop] delete source video: " <> show filepathMp4
    FSSync.rm filepathMp4
  tempExists <- FSSync.exists filepathTempVideo
  when tempExists do
    log $ "[Loop] delete temp video: " <> show filepathTempVideo
    FSSync.rm filepathTempVideo
  reversedExists <- FSSync.exists filepathReversed
  when reversedExists do
    log $ "[Loop] delete reversed video: " <> show filepathReversed
    FSSync.rm filepathReversed
  txtExists <- FSSync.exists filepathTxt
  when txtExists do
    log $ "[Loop] delete concat txt: " <> show filepathTxt
    FSSync.rm filepathTxt
  reversedFullExists <- FSSync.exists filepathReversedFull
  when reversedFullExists do
    log $ "[Loop] rename " <> show filepathReversedFull <> " into " <> show filepathMp4
    FSSync.rename filepathReversedFull filepathMp4

-- | Remove the in-place output of a failed loop stage and every intermediate
-- | file (including a partial concatenated video), so none is left behind.
loopDiscard :: String -> Effect Unit
loopDiscard filename = do
  log $ "[Loop] stage failed, delete partial output for: " <> filename
  paths <- sequence [ mp4 filename, tempVideo filename, reversed filename, txt filename, reversedFull filename ]
  traverse_ (\p -> FSSync.rm' p rmForce) paths
  where
  rmForce = { force: true, recursive: false, maxRetries: 0, retryDelay: 100 }
