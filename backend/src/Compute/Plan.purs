-- | Pure decision logic for the compute pipeline: given the previously
-- | computed state and the requested one, decide which stages must run.
module Compute.Plan where

import Prelude

import Data.Maybe (Maybe, maybe)
import Model.State.State (State(..))

-- | The optional stages of the pipeline. MP3, ID3, GIF and transcription
-- | always run, so they are not part of the plan.
type StagePlan =
  { cutDownload :: Boolean
  , audioNormalization :: Boolean
  , loopbackSpeed :: Boolean
  , loop :: Boolean
  }

-- | Which stages' output files currently exist on disk (spec:
-- | video_file_exists; all four optional stages rewrite the same <name>.mp4).
type StageOutputs =
  { videoExtraction :: Boolean
  , audioNormalization :: Boolean
  , playbackSpeed :: Boolean
  , reverseLoop :: Boolean
  }

-- | Every stage output present.
allOutputsExist :: StageOutputs
allOutputsExist =
  { videoExtraction: true
  , audioNormalization: true
  , playbackSpeed: true
  , reverseLoop: true
  }

-- | Plan from the request diff alone, assuming every stage output exists.
planStages :: Maybe State -> State -> StagePlan
planStages = planStagesWithOutputs allOutputsExist

-- | Plan from the request diff against `old` (the request the files on disk
-- | were produced for) and the existing stage outputs: a stage the diff would
-- | skip still runs when its output is missing, and so does every later stage.
planStagesWithOutputs :: StageOutputs -> Maybe State -> State -> StagePlan
planStagesWithOutputs outputs old new@(State { loopbackSpeed, reverseLoop }) =
  { cutDownload: extract
  , audioNormalization: normalize
  , loopbackSpeed: speed
  , loop: loop
  }
  where
  extract = cutDownloadRequired old new || not outputs.videoExtraction
  normalize = extract || audioNormalizationRequired old new || not outputs.audioNormalization
  speed = loopbackSpeed /= 1.0 && (normalize || not outputs.playbackSpeed)
  loop = reverseLoop && (normalize || speed || not outputs.reverseLoop)

-- | Has the field selected by `field` changed with respect to the old state?
-- | Without an old state nothing is considered changed.
changedBy :: forall a. Eq a => (State -> a) -> Maybe State -> State -> Boolean
changedBy field old new = maybe false (\o -> field o /= field new) old

shiftVideoSyncChanged :: Maybe State -> State -> Boolean
shiftVideoSyncChanged = changedBy \(State s) -> s.shiftVideoSync

reverseLoopChanged :: Maybe State -> State -> Boolean
reverseLoopChanged = changedBy \(State s) -> s.reverseLoop

loopbackSpeedChanged :: Maybe State -> State -> Boolean
loopbackSpeedChanged = changedBy \(State s) -> s.loopbackSpeed

-- | Any change to source, cut, audio shift, reverse loop or playback speed
-- | re-runs the pipeline from video extraction, so speed and shift never
-- | compound on the previous clip.
cutDownloadRequired :: Maybe State -> State -> Boolean
cutDownloadRequired old new =
  maybe true (const sourceOrCutChanged) old
  where
  sourceOrCutChanged =
    changedBy (\(State s) -> s.source) old new
      || changedBy (\(State s) -> s.cutVideo) old new
      || shiftVideoSyncChanged old new
      || reverseLoopChanged old new
      || loopbackSpeedChanged old new

videoNormalizationRequired :: Maybe State -> State -> Boolean
videoNormalizationRequired old new =
  cutDownloadRequired old new || loopbackSpeedChanged old new

audioNormalizationRequired :: Maybe State -> State -> Boolean
audioNormalizationRequired = videoNormalizationRequired

loopbackSpeedRequired :: Maybe State -> State -> Boolean
loopbackSpeedRequired old new@(State { loopbackSpeed }) =
  videoNormalizationRequired old new && loopbackSpeed /= 1.0

loopRequired :: Maybe State -> State -> Boolean
loopRequired old new@(State { reverseLoop }) =
  videoNormalizationRequired old new && reverseLoop
