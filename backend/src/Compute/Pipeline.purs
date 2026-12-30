-- | Orchestrates the ffmpeg / yt-dlp / id3 stages that turn a requested
-- | `State` into the output files, reporting progress into the store.
module Compute.Pipeline where

import Prelude

import Command.ExecaHelpers (exceptTAff, exceptTMultiple, exceptTStep)
import Command.Ffmpeg.AudioNormalization (normalizeAudio)
import Command.Ffmpeg.Gif (makeGif)
import Command.Ffmpeg.Loop (applyReverseLoop)
import Command.Ffmpeg.LoopbackSpeed (applyLoopbackSpeed)
import Command.Ffmpeg.Mp3 (extractMp3)
import Command.Ffmpeg.Transcription (makeTranscription)
import Command.Ffmpeg.Video (FfmpegInput(..), cutVideo)
import Command.Id3v2 (addId3Tags)
import Command.Ytdlp (YtdlpDownloadResult(..), YtdlpInput(..), ytdlpDownload)
import Compute.Plan (StageOutputs, planStagesWithOutputs)
import Constants (mp4, uploaded)
import Control.Monad.Except (ExceptT, runExceptT)
import Data.Either (Either)
import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Node.FS.Sync as FSSync
import InMemoryDB (Store, insertProcessStatus)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.State.State (DurationRange(..), Source(..), State(..), WURL(..))

runComputePipeline :: Maybe State -> State -> Store -> Aff (Either String Unit)
runComputePipeline mayOldState state@(State { source, filename, cutVideo: range, artist, title, shiftVideoSync, loopbackSpeed }) store =
  runExceptT do
    liftEffect $ log ("[Compute] Start pipeline for filename: " <> filename)
    outputs <- liftEffect $ existingOutputs filename
    let plan = planStagesWithOutputs outputs mayOldState state

    when plan.cutDownload
      $ stage "Video Download / Extraction"
      $ exceptTAff "Video Download / Extraction" (videoDownloadExtraction source filename range)

    when plan.audioNormalization
      $ stage "Audio Normalization"
      $ exceptTStep "Audio Normalization" (normalizeAudio filename shiftVideoSync)

    when plan.loopbackSpeed
      $ stage "Loopback Speed"
      $ exceptTStep "Loopback Speed" (applyLoopbackSpeed filename loopbackSpeed)

    when plan.loop
      $ stage "Loop"
      $ exceptTStep "Loop" (applyReverseLoop filename)

    stage "MP3 extraction" $ exceptTStep "MP3 extraction" (extractMp3 filename)
    stage "ID3 tags" $ exceptTAff "ID3 tags" (addId3Tags filename artist title)
    stage "Gif Creation" $ exceptTMultiple "Gif Creation" (makeGif state)
    stage "Transcription Creation" $ exceptTMultiple "Transcription Creation" (makeTranscription state)

    liftEffect $ log ("[Compute] Pipeline completed for filename: " <> filename)
  where
  -- Publish the stage as the current process status, then run it.
  stage :: String -> ExceptT String Aff Unit -> ExceptT String Aff Unit
  stage label action = do
    liftEffect $ insertProcessStatus filename (Pending label) store
    action

videoDownloadExtraction :: Source -> String -> DurationRange -> Aff Unit
videoDownloadExtraction source filename = extractClipVideo source filename filename

-- | Produces `<outputName>.mp4` with the clip section of the source. A local
-- | file is read from the upload stored under `uploadName`.
extractClipVideo :: Source -> String -> String -> DurationRange -> Aff Unit
extractClipVideo (WebURL (WURL url)) _ outputName (DurationRange { start, end }) = do
  result <- ytdlpDownload (YtdlpInput { url, filename: outputName, maybeStart: Just start, maybeEnd: Just end, streaming: false })
  case result of
    YtdlpDownloadResult r
      | r.failed || r.exitCode /= 0 -> liftEffect $ throwMinsiError (YtdlpError r.stderr)
      | otherwise -> pure unit
    YtdlpDownloadProcess _ -> liftEffect $ throwMinsiError (YtdlpError "Streaming download is not implemented yet")
extractClipVideo (LocalFile _) uploadName outputName (DurationRange { start, end }) = do
  fn <- liftEffect $ uploaded uploadName
  void $ cutVideo (FfmpegInput { input: fn, filename: outputName, maybeStart: Just start, maybeEnd: Just end })

-- | Which stage outputs exist on disk. Every optional stage rewrites
-- | `<name>.mp4` in place, so they share that one file.
existingOutputs :: String -> Effect StageOutputs
existingOutputs filename = do
  present <- mp4 filename >>= FSSync.exists
  pure
    { videoExtraction: present
    , audioNormalization: present
    , playbackSpeed: present
    , reverseLoop: present
    }
